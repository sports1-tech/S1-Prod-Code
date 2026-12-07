import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../services/analytics_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/tournament_covers.dart';
import '../widgets/app_shell.dart';
import '../widgets/common.dart';
import '../widgets/live_ui.dart';
import '../widgets/venue_photo_strip.dart';

Color get _ink => AppColors.pick(const Color(0xFF111827), AppColors.textPrimary);
Color get _muted => AppColors.pick(const Color(0xFF4B5563), AppColors.textSecondary);
Color get _line => AppColors.pick(const Color(0xFFE5E7EB), AppColors.divider);
Color get _chipBg => AppColors.pick(const Color(0xFFF1F3F5), AppColors.surfaceMuted);
const _activeGreen = Color(0xFF111111);

/// Public badminton tournaments.
class TournamentsPage extends StatefulWidget {
  final TournamentStatus? initialSection;

  const TournamentsPage({super.key, this.initialSection});

  @override
  State<TournamentsPage> createState() => _TournamentsPageState();
}

enum _When { any, thisWeek, thisMonth, next30 }

enum _Kind { singles, doubles, mixed }

enum _Gender { men, women, mixed }

class _TournamentsPageState extends State<TournamentsPage> {
  late TournamentStatus? _status = widget.initialSection;
  final _search = TextEditingController();
  bool _filtersOpen = false;
  String? _city;
  _When _when = _When.any;
  _Kind? _kind;
  TournamentFormat? _format;
  _Gender? _gender;
  CategoryFamily? _age;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  int get _activeFilterCount {
    var n = 0;
    if (_city != null) n++;
    if (_when != _When.any) n++;
    if (_kind != null) n++;
    if (_format != null) n++;
    if (_gender != null) n++;
    if (_age != null) n++;
    return n;
  }

  void _clearFilters() {
    setState(() {
      _city = null;
      _when = _When.any;
      _kind = null;
      _format = null;
      _gender = null;
      _age = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      fillViewport: true,
      showFooter: false,
      body: ListenableBuilder(
        listenable: AppState.instance,
        builder: (context, _) {
          final state = AppState.instance;
          final live = state.byStatus(TournamentStatus.live)
            ..sort((a, b) => a.start.compareTo(b.start));
          final upcoming = state.byStatus(TournamentStatus.upcoming)
            ..sort((a, b) => a.start.compareTo(b.start));
          final completed = state.byStatus(TournamentStatus.completed)
            ..sort((a, b) => b.start.compareTo(a.start));
          final pool = switch (_status) {
            TournamentStatus.upcoming => upcoming,
            TournamentStatus.live => live,
            TournamentStatus.completed => completed,
            _ => [...live, ...upcoming, ...completed],
          };
          final cities = _cities([...live, ...upcoming, ...completed]);
          final city = _city != null && cities.contains(_city) ? _city : null;
          final query = _search.text.trim().toLowerCase();
          final now = DateTime.now();
          final showing = pool.where((t) {
            if (query.isNotEmpty) {
              final hay = [
                t.name,
                t.location,
                t.organizerName,
              ].join(' ').toLowerCase();
              if (!hay.contains(query)) return false;
            }
            if (city != null && _cityOf(t) != city) return false;
            if (!_inWindow(t, now)) return false;
            if (_format != null && t.format != _format) return false;
            if (_kind != null && !t.categories.any(_kindMatches)) return false;
            if (_gender != null && !t.categories.any(_genderMatches)) {
              return false;
            }
            if (_age != null &&
                !t.categories.any((c) => c.band.family == _age)) {
              return false;
            }
            return true;
          }).toList();
          final activeFilters = _activeFilterCount;

          return LayoutBuilder(
            builder: (context, constraints) {
              final phone = constraints.maxWidth < 640;
              if (!phone) {
                return ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    _framed(
                      const EdgeInsets.fromLTRB(20, 16, 20, 0),
                      _browseHeader(
                        query: query,
                        activeFilters: activeFilters,
                        cities: cities,
                        city: city,
                      ),
                    ),
                    _framed(
                      const EdgeInsets.symmetric(horizontal: 20),
                      showing.isEmpty
                          ? const EmptyStateBox(
                              'No tournaments match these filters',
                            )
                          : _grid(showing),
                    ),
                    const SizedBox(height: 20),
                    const AppFooter(),
                  ],
                );
              }
              final rows = showing.isEmpty ? 1 : showing.length;
              return ListView.builder(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            itemCount: rows + 2,
            itemBuilder: (context, index) {
              if (index == rows + 1) return const AppFooter();
              final body = index == 0
                  ? _browseHeader(
                      query: query,
                      activeFilters: activeFilters,
                      cities: cities,
                      city: city,
                    )
                  : showing.isEmpty
                      ? const EmptyStateBox(
                          'No tournaments match these filters',
                        )
                      : Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: RepaintBoundary(
                            child: _TournamentCard(
                              key: ValueKey(showing[index - 1].id),
                              tournament: showing[index - 1],
                            ),
                          ),
                        );
              return _framed(
                EdgeInsets.fromLTRB(20, index == 0 ? 16 : 0, 20, 0),
                body,
              );
            },
          );
            },
          );
        },
      ),
    );
  }

  Widget _framed(EdgeInsets padding, Widget child) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(padding: padding, child: child),
      ),
    );
  }

  Widget _grid(List<Tournament> items) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 980 ? 3 : 2;
        const gap = 16.0;
        final width = (constraints.maxWidth - (cols - 1) * gap) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final t in items)
              SizedBox(
                width: width,
                child: RepaintBoundary(
                  child: _TournamentCard(
                    key: ValueKey(t.id),
                    tournament: t,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _browseHeader({
    required String query,
    required int activeFilters,
    required List<String> cities,
    required String? city,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
                const SizedBox(height: 4),
                Text(
                  'Tournaments',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 16),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (label, status) in [
                        ('All', null),
                        ('Live', TournamentStatus.live),
                        ('Upcoming', TournamentStatus.upcoming),
                        ('Completed', TournamentStatus.completed),
                      ]) ...[
                        _StatusChip(
                          label: label,
                          selected: _status == status,
                          onTap: () => setState(() => _status = status),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 560;
                    final search = TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search tournaments, venue, organiser…',
                        prefixIcon: Icon(Icons.search, color: _muted, size: 22),
                        suffixIcon: query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: () {
                                  _search.clear();
                                  setState(() {});
                                },
                                icon: Icon(Icons.close, color: _muted, size: 20),
                              ),
                        filled: true,
                        fillColor: _chipBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    );
                    final filterBtn = _FilterToggle(
                      open: _filtersOpen,
                      activeCount: activeFilters,
                      onTap: () =>
                          setState(() => _filtersOpen = !_filtersOpen),
                    );
                    if (wide) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: search),
                          const SizedBox(width: 10),
                          filterBtn,
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        search,
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: filterBtn,
                        ),
                      ],
                    );
                  },
                ),
                if (_filtersOpen) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Filter',
                              style: TextStyle(
                                color: _ink,
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                            const Spacer(),
                            if (activeFilters > 0)
                              TextButton(
                                onPressed: _clearFilters,
                                child: const Text('Clear all'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 10,
                          children: _filters(cities, city),
                        ),
                      ],
                    ),
                  ),
                ] else if (activeFilters > 0) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '$activeFilters filter${activeFilters == 1 ? '' : 's'} on',
                        style: TextStyle(
                          color: _muted,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      TextButton(
                        onPressed: _clearFilters,
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: const Text('Clear'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
      ],
    );
  }

  List<Widget> _filters(List<String> cities, String? city) {
    return [
      _FilterMenu<String?>(
        label: 'Location',
        value: city,
        valueLabel: city,
        options: [for (final c in cities) (c, c)],
        onChanged: (v) => setState(() => _city = v),
      ),
      _FilterMenu<_When>(
        label: 'Date',
        value: _when == _When.any ? null : _when,
        valueLabel: switch (_when) {
          _When.any => null,
          _When.thisWeek => 'This week',
          _When.thisMonth => 'This month',
          _When.next30 => 'Next 30 days',
        },
        options: const [
          (_When.thisWeek, 'This week'),
          (_When.thisMonth, 'This month'),
          (_When.next30, 'Next 30 days'),
        ],
        onChanged: (v) => setState(() => _when = v ?? _When.any),
      ),
      _FilterMenu<_Kind>(
        label: 'Category',
        value: _kind,
        valueLabel: _kind == null ? null : _kindLabel(_kind!),
        options: [for (final k in _Kind.values) (k, _kindLabel(k))],
        onChanged: (v) => setState(() => _kind = v),
      ),
      _FilterMenu<TournamentFormat>(
        label: 'Type',
        value: _format,
        valueLabel: _format?.label,
        options: [for (final f in TournamentFormatX.hostable) (f, f.label)],
        onChanged: (v) => setState(() => _format = v),
      ),
      _FilterMenu<_Gender>(
        label: 'Gender',
        value: _gender,
        valueLabel: _gender == null ? null : _genderLabel(_gender!),
        options: [for (final g in _Gender.values) (g, _genderLabel(g))],
        onChanged: (v) => setState(() => _gender = v),
      ),
      _FilterMenu<CategoryFamily>(
        label: 'Age Group',
        value: _age,
        valueLabel: _age == null ? null : _ageLabel(_age!),
        options: [for (final a in CategoryFamily.values) (a, _ageLabel(a))],
        onChanged: (v) => setState(() => _age = v),
      ),
    ];
  }

  static String _kindLabel(_Kind k) => switch (k) {
        _Kind.singles => 'Singles',
        _Kind.doubles => 'Doubles',
        _Kind.mixed => 'Mixed',
      };

  static String _genderLabel(_Gender g) => switch (g) {
        _Gender.men => 'Men / Boys',
        _Gender.women => 'Women / Girls',
        _Gender.mixed => 'Mixed',
      };

  static String _ageLabel(CategoryFamily f) => switch (f) {
        CategoryFamily.open => 'Open',
        CategoryFamily.junior => 'Junior',
        CategoryFamily.veteran => 'Veteran',
      };

  bool _kindMatches(LeaderboardCategory c) => switch (_kind!) {
        _Kind.singles => !c.isDoubles,
        _Kind.doubles =>
          c.isDoubles && c.kind != CategoryEventKind.mixedDoubles,
        _Kind.mixed => c.kind == CategoryEventKind.mixedDoubles,
      };

  bool _genderMatches(LeaderboardCategory c) {
    final k = c.kind;
    return switch (_gender!) {
      _Gender.men => k == CategoryEventKind.mensSingles ||
          k == CategoryEventKind.mensDoubles ||
          k == CategoryEventKind.boysSingles ||
          k == CategoryEventKind.boysDoubles,
      _Gender.women => k == CategoryEventKind.womensSingles ||
          k == CategoryEventKind.womensDoubles ||
          k == CategoryEventKind.girlsSingles ||
          k == CategoryEventKind.girlsDoubles,
      _Gender.mixed => k == CategoryEventKind.mixedDoubles,
    };
  }

  bool _inWindow(Tournament t, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return switch (_when) {
      _When.any => true,
      _When.thisWeek => !t.end.isBefore(today) &&
          t.start.isBefore(today.add(const Duration(days: 7))),
      _When.thisMonth =>
        t.start.year == now.year && t.start.month == now.month ||
            t.end.year == now.year && t.end.month == now.month,
      _When.next30 => !t.end.isBefore(today) &&
          t.start.isBefore(today.add(const Duration(days: 30))),
    };
  }

  List<String> _cities(List<Tournament> events) {
    final set = <String>{};
    for (final t in events) {
      final city = _cityOf(t);
      if (city.isNotEmpty) set.add(city);
    }
    final list = set.toList()..sort();
    return list;
  }

  String _cityOf(Tournament t) {
    final parts = t.location
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '';
    final pick = parts.length >= 2 && parts.last.toLowerCase() == 'india'
        ? parts[parts.length - 2]
        : parts.last;
    if (_looksLikeVenue(pick)) return '';
    return pick;
  }

  bool _looksLikeVenue(String value) {
    final text = value.toLowerCase();
    const hints = [
      'academy',
      'complex',
      'arena',
      'club',
      'hub',
      'court',
      'stadium',
      'gymkhana',
      'foundation',
      'foundary',
      'centre',
      'center',
      'ground',
      'indoor',
      'sports',
      'hall',
    ];
    return hints.any(text.contains);
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _StatusChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _activeGreen : _chipBg,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : _ink,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              fontSize: 14,
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterToggle extends StatelessWidget {
  final bool open;
  final int activeCount;
  final VoidCallback onTap;

  const _FilterToggle({
    required this.open,
    required this.activeCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final active = activeCount > 0 || open;
    return Material(
      color: active ? _activeGreen.withValues(alpha: 0.1) : _chipBg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? _activeGreen : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.tune,
                size: 20,
                color: active ? _activeGreen : _ink,
              ),
              const SizedBox(width: 8),
              Text(
                'Filter',
                style: TextStyle(
                  color: active ? _activeGreen : _ink,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
              if (activeCount > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: _activeGreen,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$activeCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 4),
              Icon(
                open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                size: 20,
                color: active ? _activeGreen : _muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pill that opens a menu of options; shows the picked value in place of
/// [label] and offers "All" to clear it.
class _FilterMenu<T> extends StatelessWidget {
  final String label;
  final T? value;
  final String? valueLabel;
  final List<(T, String)> options;
  final ValueChanged<T?> onChanged;

  const _FilterMenu({
    required this.label,
    required this.value,
    required this.valueLabel,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final active = value != null;
    return PopupMenuButton<int>(
      tooltip: label,
      position: PopupMenuPosition.under,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (i) => onChanged(i < 0 ? null : options[i].$1),
      itemBuilder: (context) => [
        PopupMenuItem(value: -1, child: Text('All ${label.toLowerCase()}s')),
        for (var i = 0; i < options.length; i++)
          PopupMenuItem(
            value: i,
            child: Text(
              options[i].$2,
              style: TextStyle(
                fontWeight:
                    options[i].$1 == value ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        decoration: BoxDecoration(
          color: active ? _activeGreen.withValues(alpha: 0.1) : _chipBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? _activeGreen : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: Text(
                valueLabel ?? label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active ? _activeGreen : _ink,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 13.5,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.keyboard_arrow_down,
              size: 18,
              color: active ? _activeGreen : _muted,
            ),
          ],
        ),
      ),
    );
  }
}

class _TournamentCard extends StatelessWidget {
  final Tournament tournament;

  const _TournamentCard({super.key, required this.tournament});

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    final cover =
        (t.bannerImageUrl != null && t.bannerImageUrl!.trim().isNotEmpty)
            ? t.bannerImageUrl!.trim()
            : (t.venueImageUrls.isNotEmpty ? t.venueImageUrls.first : '');
    final kinds = [
      if (t.categories.any((c) => !c.isDoubles)) 'Singles',
      if (t.categories
          .any((c) => c.isDoubles && c.kind != CategoryEventKind.mixedDoubles))
        'Doubles',
      if (t.categories.any((c) => c.kind == CategoryEventKind.mixedDoubles))
        'Mixed',
    ];

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          unawaited(AnalyticsService.instance.logTournamentBannerClick(
            tournamentId: t.id,
            tournamentName: t.name,
            source: 'tournaments_list',
          ));
          context.go('/tournament/${t.id}');
        },
        child: Ink(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(16)),
                child: SizedBox(
                  height: 132,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (cover.isEmpty)
                        Image.asset(
                          TournamentCovers.forTournament(t.id),
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.low,
                          cacheWidth: 720,
                        )
                      else
                        HostedImage(
                          source: cover,
                          expand: true,
                          cacheWidth: 720,
                        ),
                      Positioned(left: 12, top: 12, child: _badge(t)),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _ink,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _infoRow(
                            Icons.calendar_month_outlined,
                            Fmt.range(t.start, t.end),
                          ),
                          if (t.location.trim().isNotEmpty) ...[
                            const SizedBox(height: 6),
                            _infoRow(Icons.location_on, t.location),
                          ],
                          if (kinds.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final k in kinds)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _chipBg,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      k,
                                      style: TextStyle(
                                        color: _ink,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: _muted),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 16, color: _ink),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: _muted, fontSize: 13.5),
          ),
        ),
      ],
    );
  }

  Widget _badge(Tournament t) {
    if (t.status == TournamentStatus.live) {
      return const LiveBadge(label: 'Live Now', fontSize: 12.5);
    }
    final open = t.acceptsRegistration &&
        DateTime.now().isBefore(t.effectiveRegistrationCloses);
    final (bg, fg, label) = switch (t.status) {
      TournamentStatus.live => (
          const Color(0xFFEF4444),
          Colors.white,
          'Live Now'
        ),
      TournamentStatus.completed => (
          const Color(0xFF374151),
          Colors.white,
          'Completed'
        ),
      _ when open => (
          const Color(0xFF111111),
          Colors.white,
          'Registration Open'
        ),
      TournamentStatus.upcoming => (
          const Color(0xFF374151),
          Colors.white,
          'Registration Closed'
        ),
      _ => (const Color(0xFF111111), Colors.white, 'Upcoming'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w700,
          fontSize: 12.5,
        ),
      ),
    );
  }
}
