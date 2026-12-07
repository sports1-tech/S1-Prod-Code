import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/match_card_dedupe.dart';
import '../utils/open_match.dart';
import '../utils/share_link.dart';
import 'app_shell.dart';
import 'live_ui.dart';

enum LiveTab { live, upcoming, completed, schedule, courts }

extension LiveTabX on LiveTab {
  String get label => switch (this) {
        LiveTab.live => 'Live',
        LiveTab.upcoming => 'Upcoming',
        LiveTab.completed => 'Completed',
        LiveTab.schedule => 'Schedule',
        LiveTab.courts => 'Courts',
      };

  static LiveTab parse(String? raw) => LiveTab.values.firstWhere(
        (t) => t.name == raw,
        orElse: () => LiveTab.live,
      );
}

/// Live tournament screen: hero, tabs, live / upcoming / completed matches,
/// order of play and courts overview.
class LiveTournamentView extends StatefulWidget {
  final String tournamentId;
  final LiveTab initialTab;

  const LiveTournamentView({
    super.key,
    required this.tournamentId,
    this.initialTab = LiveTab.live,
  });

  @override
  State<LiveTournamentView> createState() => _LiveTournamentViewState();
}

class _LiveTournamentViewState extends State<LiveTournamentView> {
  late LiveTab _tab = widget.initialTab;
  int? _day;
  String? _court;
  bool _allLive = false;
  final Map<String, LiveMatchStatus> _seen = {};

  AppState get _state => AppState.instance;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_state, LivePrefs.instance]),
      builder: (context, _) {
        final t = _state.tournamentById(widget.tournamentId);
        if (t == null) return _notFound(context);
        final data = _LiveData.of(_state, t);
        _announceAlerts(data.all);
        final wide = LiveUi.isWide(context);
        final page = !wide
            ? ColoredBox(
                color: const Color(0xFFE4E2DC),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(maxWidth: LiveUi.phoneMax),
                    child: ColoredBox(
                      color: LiveUi.page,
                      child: _scroll(t, data, wide: false),
                    ),
                  ),
                ),
              )
            : ColoredBox(
                color: LiveUi.page,
                child: _scroll(t, data, wide: true),
              );
        // Umpire action flashes belong on Watch Live / scoreboard screens only —
        // not on this tournament Live tab listing.
        return page;
      },
    );
  }

  Widget _notFound(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Tournament not found',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => context.go('/live'),
              child: const Text('← All live tournaments'),
            ),
          ],
        ),
      ),
    );
  }

  void _announceAlerts(List<LiveMatch> all) {
    final first = _seen.isEmpty;
    final wentLive = <LiveMatch>[];
    for (final m in all) {
      final before = _seen[m.id];
      if (!first &&
          before != null &&
          before != LiveMatchStatus.live &&
          m.status == LiveMatchStatus.live &&
          LivePrefs.instance.alerting(m.id)) {
        wentLive.add(m);
      }
      _seen[m.id] = m.status;
    }
    if (wentLive.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final m in wentLive) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${LiveUi.sideLabel(m.teamA)} vs ${LiveUi.sideLabel(m.teamB)} '
              'is live${m.court.isEmpty ? '' : ' on ${m.court}'}',
            ),
            action: SnackBarAction(
              label: 'Watch',
              onPressed: () => openMatchScoreboard(context, m.id),
            ),
          ),
        );
      }
    });
  }

  // ---------------------------------------------------------------- layout

  Widget _scroll(Tournament t, _LiveData data, {required bool wide}) {
    final heroTab = _tab == LiveTab.live;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: heroTab
              ? _Hero(tournament: t, data: data, wide: wide, onShare: _share)
              : _CompactHeader(
                  tournament: t,
                  wide: wide,
                  onShare: () => _share(t),
                ),
        ),
        SliverToBoxAdapter(
          child: _Constrained(
            wide: wide,
            child: _Tabs(
              selected: _tab,
              hasLive: data.live.isNotEmpty,
              onSelect: (tab) => _select(t, tab),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: _Constrained(
            wide: wide,
            child: Padding(
              padding:
                  EdgeInsets.fromLTRB(wide ? 0 : 16, 18, wide ? 0 : 16, 40),
              child: _body(t, data, wide),
            ),
          ),
        ),
      ],
    );
  }

  void _select(Tournament t, LiveTab tab) => setState(() => _tab = tab);

  Future<void> _share(Tournament t) async {
    await Clipboard.setData(ClipboardData(text: ShareLink.live(t.id)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Live scores link copied')),
    );
  }

  Widget _body(Tournament t, _LiveData data, bool wide) {
    return switch (_tab) {
      LiveTab.live => _liveTab(t, data, wide),
      LiveTab.upcoming => _upcomingTab(t, data, wide),
      LiveTab.completed => _completedTab(data, wide),
      LiveTab.schedule => _scheduleTab(t, data, wide),
      LiveTab.courts => _courtsTab(t, data, wide),
    };
  }

  // ---------------------------------------------------------------- tabs

  Widget _liveTab(Tournament t, _LiveData data, bool wide) {
    final liveShown =
        _allLive ? data.live : data.live.take(wide ? 4 : 2).toList();
    final liveSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiveSectionTitle(
          'Live Matches',
          action: data.live.length > liveShown.length || _allLive
              ? (_allLive ? 'Show less' : 'View All')
              : 'View All',
          onAction: () => data.live.length > (wide ? 4 : 2)
              ? setState(() => _allLive = !_allLive)
              : setState(() => _tab = LiveTab.courts),
        ),
        if (data.live.isEmpty)
          const _EmptyCard('No match is on court right now. '
              'Upcoming matches start here as soon as scoring begins.')
        else
          for (final m in liveShown) ...[
            _LiveMatchCard(match: m),
            const SizedBox(height: 12),
          ],
      ],
    );
    final upcoming = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiveSectionTitle(
          'Upcoming Matches',
          action: 'View All',
          onAction: () => setState(() => _tab = LiveTab.upcoming),
        ),
        if (data.upcoming.isEmpty)
          const _EmptyCard('No upcoming matches scheduled.')
        else
          for (final m in data.upcoming.take(3)) ...[
            _UpcomingRow(match: m),
            const SizedBox(height: 10),
          ],
      ],
    );
    final completed = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiveSectionTitle(
          'Completed Matches',
          action: 'View All',
          onAction: () => setState(() => _tab = LiveTab.completed),
        ),
        if (data.finished.isEmpty)
          const _EmptyCard('Finished matches and results appear here.')
        else
          for (final m in data.finished.take(3)) ...[
            _CompletedRow(match: m),
            const SizedBox(height: 10),
          ],
      ],
    );
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          liveSection,
          const SizedBox(height: 14),
          upcoming,
          const SizedBox(height: 14),
          completed,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 6, child: liveSection),
        const SizedBox(width: 24),
        Expanded(
          flex: 5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [upcoming, const SizedBox(height: 14), completed],
          ),
        ),
      ],
    );
  }

  int _activeDay(_LiveData data) {
    if (_day != null && _day! < data.days.length) return _day!;
    final today = DateUtils.dateOnly(DateTime.now());
    final i = data.days.indexWhere((d) => d == today);
    if (i >= 0) return i;
    final next = data.days.indexWhere(
      (d) => data.upcoming.any((m) => _sameDay(m.startTime, d)),
    );
    return next >= 0 ? next : 0;
  }

  Widget _dayChips(_LiveData data) {
    final active = _activeDay(data);
    return SizedBox(
      height: 62,
      child: Row(
        children: [
          for (var i = 0; i < data.days.length && i < 7; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _DayChip(
                day: data.days[i],
                index: i,
                selected: i == active,
                onTap: () => setState(() => _day = i),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _courtFilter(Tournament t, _LiveData data) {
    return PopupMenuButton<String>(
      tooltip: 'Filter by court',
      onSelected: (v) => setState(() => _court = v.isEmpty ? null : v),
      itemBuilder: (_) => [
        const PopupMenuItem(value: '', child: Text('All Courts')),
        for (final c in data.courts) PopupMenuItem(value: c, child: Text(c)),
      ],
      child: Row(
        children: [
          Text(
            _court ?? 'All Courts',
            style: TextStyle(
              color: LiveUi.ink,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
            ),
          ),
          Icon(Icons.keyboard_arrow_down, size: 18, color: LiveUi.ink),
        ],
      ),
    );
  }

  Widget _upcomingTab(Tournament t, _LiveData data, bool wide) {
    final day = data.days[_activeDay(data)];
    final order = data.upcoming
        .where((m) => _sameDay(m.startTime, day))
        .where((m) => _court == null || m.court == _court)
        .toList();
    final orderOfPlay = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiveSectionTitle('Order of Play', trailing: _courtFilter(t, data)),
        if (order.isEmpty)
          _EmptyCard(
            'No upcoming matches on ${Fmt.dateShort(day)}'
            '${_court == null ? '' : ' · $_court'}.',
          )
        else
          for (final m in order) ...[
            _UpcomingRow(match: m),
            const SizedBox(height: 10),
          ],
        const SizedBox(height: 4),
        OutlinedButton(
          onPressed: () => setState(() => _tab = LiveTab.schedule),
          style: OutlinedButton.styleFrom(
            foregroundColor: LiveUi.ink,
            backgroundColor: Colors.white,
            side: BorderSide(color: LiveUi.line),
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('View Full Schedule',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              SizedBox(width: 6),
              Icon(Icons.arrow_forward, size: 16),
            ],
          ),
        ),
      ],
    );
    final courts = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiveSectionTitle(
          'Courts Overview',
          trailing: Text(
            '${data.courts.length} Courts',
            style: TextStyle(color: LiveUi.muted, fontSize: 12.5),
          ),
        ),
        if (wide)
          _courtGrid(data, columns: 2)
        else
          SizedBox(
            height: 196,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: data.courts.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) => SizedBox(
                width: 150,
                child: _CourtCard(
                  court: data.courts[i],
                  current: data.onCourt(data.courts[i]),
                ),
              ),
            ),
          ),
      ],
    );
    final top = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_dayChips(data), const SizedBox(height: 22)],
    );
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [top, orderOfPlay, const SizedBox(height: 26), courts],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        top,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 6, child: orderOfPlay),
            const SizedBox(width: 24),
            Expanded(flex: 5, child: courts),
          ],
        ),
      ],
    );
  }

  Widget _completedTab(_LiveData data, bool wide) {
    if (data.finished.isEmpty) {
      return const _EmptyCard('Finished matches and results appear here.');
    }
    return _grid(
      [for (final m in data.finished) _CompletedRow(match: m)],
      columns: wide ? 2 : 1,
      title: 'Completed Matches',
    );
  }

  Widget _scheduleTab(Tournament t, _LiveData data, bool wide) {
    final day = data.days[_activeDay(data)];
    final matches = data.all
        .where((m) => _sameDay(m.startTime, day))
        .where((m) => _court == null || m.court == _court)
        .toList()
      ..sort((a, b) {
        final c = a.startTime.compareTo(b.startTime);
        return c != 0 ? c : a.fixtureOrder.compareTo(b.fixtureOrder);
      });
    final sessions = t.categorySchedule
        .where((e) => _sameDay(e.startsAt, day))
        .toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _dayChips(data),
        const SizedBox(height: 22),
        if (sessions.isNotEmpty) ...[
          const LiveSectionTitle('Category Sessions'),
          _WhiteCard(
            child: Column(
              children: [
                for (var i = 0; i < sessions.length; i++) ...[
                  if (i > 0) Divider(height: 18, color: LiveUi.line),
                  Row(
                    children: [
                      SizedBox(
                        width: 82,
                        child: Text(
                          LiveUi.time(sessions[i].startsAt),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          sessions[i].note.isEmpty
                              ? sessions[i].category.label
                              : '${sessions[i].category.label} · ${sessions[i].note}',
                          style: TextStyle(color: LiveUi.ink),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 22),
        ],
        LiveSectionTitle('Full Schedule', trailing: _courtFilter(t, data)),
        if (matches.isEmpty)
          _EmptyCard('No matches scheduled on ${Fmt.dateShort(day)}.')
        else
          _grid(
            [
              for (final m in matches)
                switch (m.status) {
                  LiveMatchStatus.live => _ScheduleLiveRow(match: m),
                  LiveMatchStatus.upcoming => _UpcomingRow(match: m),
                  LiveMatchStatus.finished => _CompletedRow(match: m),
                },
            ],
            columns: wide ? 2 : 1,
          ),
      ],
    );
  }

  Widget _courtsTab(Tournament t, _LiveData data, bool wide) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiveSectionTitle(
          'Courts Overview',
          trailing: Text(
            '${data.courts.length} Courts',
            style: TextStyle(color: LiveUi.muted, fontSize: 12.5),
          ),
        ),
        _courtGrid(data, columns: wide ? 4 : 2),
      ],
    );
  }

  Widget _courtGrid(_LiveData data, {required int columns}) {
    return LayoutBuilder(
      builder: (context, c) {
        const gap = 10.0;
        final w = (c.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final court in data.courts)
              SizedBox(
                width: w,
                child: _CourtCard(court: court, current: data.onCourt(court)),
              ),
          ],
        );
      },
    );
  }

  Widget _grid(List<Widget> children, {required int columns, String? title}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) LiveSectionTitle(title),
        LayoutBuilder(
          builder: (context, c) {
            const gap = 10.0;
            final w = (c.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final w0 in children) SizedBox(width: w, child: w0)
              ],
            );
          },
        ),
      ],
    );
  }
}

bool _sameDay(DateTime a, DateTime day) {
  final l = a.toLocal();
  return l.year == day.year && l.month == day.month && l.day == day.day;
}

/// Derived lists for one tournament.
class _LiveData {
  final List<LiveMatch> all;
  final List<LiveMatch> live;
  final List<LiveMatch> upcoming;
  final List<LiveMatch> finished;
  final List<DateTime> days;
  final List<String> courts;
  final int players;

  _LiveData({
    required this.all,
    required this.live,
    required this.upcoming,
    required this.finished,
    required this.days,
    required this.courts,
    required this.players,
  });

  static _LiveData of(AppState state, Tournament t) {
    final all = dedupeMatchCards(state.matchesFor(t.id)).toList();
    final live = all.where((m) => m.status == LiveMatchStatus.live).toList()
      ..sort((a, b) => a.court.compareTo(b.court));
    final upcoming = all
        .where((m) =>
            m.status == LiveMatchStatus.upcoming &&
            m.teamA != 'BYE' &&
            m.teamB != 'BYE')
        .toList()
      ..sort((a, b) {
        final c = a.startTime.compareTo(b.startTime);
        return c != 0 ? c : a.fixtureOrder.compareTo(b.fixtureOrder);
      });
    final finished = all
        .where((m) =>
            m.status == LiveMatchStatus.finished &&
            m.teamA != 'BYE' &&
            m.teamB != 'BYE')
        .toList()
      ..sort((a, b) => (b.playedEndedAt ?? b.startTime)
          .compareTo(a.playedEndedAt ?? a.startTime));

    final days = <DateTime>[];
    var d = DateUtils.dateOnly(t.start.toLocal());
    final last = DateUtils.dateOnly(t.end.toLocal());
    while (!d.isAfter(last) && days.length < 14) {
      days.add(d);
      d = DateTime(d.year, d.month, d.day + 1);
    }
    for (final m in all) {
      final md = DateUtils.dateOnly(m.startTime.toLocal());
      if (!days.contains(md) && days.length < 14) days.add(md);
    }
    if (days.isEmpty) days.add(DateUtils.dateOnly(DateTime.now()));
    days.sort();

    // Public live view uses only the courts set when the event was hosted.
    final courts = <String>[...t.courtLabels];

    final registered = state.confirmedRegistrationsFor(t.id);
    var players = registered;
    if (players == 0) {
      final names = <String>{};
      for (final m in all) {
        if (!LiveMatch.isPlaceholderSide(m.teamA)) names.add(m.teamA.trim());
        if (!LiveMatch.isPlaceholderSide(m.teamB)) names.add(m.teamB.trim());
      }
      players = names.length;
    }

    return _LiveData(
      all: all,
      live: live,
      upcoming: upcoming,
      finished: finished,
      days: days,
      courts: courts,
      players: players,
    );
  }

  /// Live match on [court], else the next one scheduled there.
  LiveMatch? onCourt(String court) {
    for (final m in live) {
      if (m.court == court) return m;
    }
    for (final m in upcoming) {
      if (m.court == court) return m;
    }
    return null;
  }
}

class _Constrained extends StatelessWidget {
  final bool wide;
  final Widget child;

  const _Constrained({required this.wide, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!wide) return child;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: child,
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ header

class _CircleAction extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final Color? color;

  const _CircleAction({
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.35),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white24),
          ),
          child: Icon(icon, color: color ?? Colors.white, size: 20),
        ),
      ),
    );
  }
}

void _back(BuildContext context) => AppBackButton.goBack(context);

class _Hero extends StatelessWidget {
  final Tournament tournament;
  final _LiveData data;
  final bool wide;
  final void Function(Tournament) onShare;

  const _Hero({
    required this.tournament,
    required this.data,
    required this.wide,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    final isLive = data.live.isNotEmpty || t.status == TournamentStatus.live;
    final parts = t.location.split(',');
    final venue = parts.first.trim();
    final area = parts.length > 1 ? parts.sublist(1).join(',').trim() : '';
    final content = Padding(
      padding: EdgeInsets.fromLTRB(wide ? 0 : 16, 12, wide ? 0 : 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _CircleAction(
                icon: Icons.arrow_back,
                tooltip: 'Back',
                onTap: () => _back(context),
              ),
              const Spacer(),
              _CircleAction(
                icon: Icons.ios_share,
                tooltip: 'Share',
                onTap: () => onShare(t),
              ),
              const SizedBox(width: 10),
              ListenableBuilder(
                listenable: LivePrefs.instance,
                builder: (context, _) {
                  final liked = LivePrefs.instance.liked(t.id);
                  return _CircleAction(
                    icon: liked ? Icons.favorite : Icons.favorite_border,
                    color: liked ? LiveUi.live : null,
                    tooltip: liked ? 'Unlike' : 'Like tournament',
                    onTap: () {
                      final on = LivePrefs.instance.toggleLike(t.id);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(on
                              ? 'Added ${t.name} to liked tournaments'
                              : 'Removed from liked tournaments'),
                        ),
                      );
                    },
                  );
                },
              ),
            ],
          ),
          SizedBox(height: wide ? 70 : 64),
          if (isLive)
            const LiveBadge(label: 'LIVE NOW', fontSize: 12)
          else
            StatusPill(
              label: t.status.label.toUpperCase(),
              background: Colors.white24,
              foreground: Colors.white,
            ),
          const SizedBox(height: 10),
          Text(
            t.name,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: wide ? 40 : 30,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 26,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.start,
            children: [
              _HeroInfo(
                icon: Icons.calendar_today_outlined,
                line1: _dateRange(t.start, t.end),
              ),
              if (t.location.trim().isNotEmpty)
                _HeroInfo(
                  icon: Icons.location_on_outlined,
                  line1: venue,
                  line2: area.isEmpty ? null : area,
                ),
            ],
          ),
          const SizedBox(height: 18),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: wide ? 640 : double.infinity),
            child: _StatsStrip(
              items: [
                (Icons.groups_outlined, '${data.players}', 'Players'),
                (
                  Icons.category_outlined,
                  '${t.categories.length}',
                  'Categories'
                ),
                (Icons.grid_view, '${t.courtCount}', 'Courts'),
                (Icons.sports_tennis, '${data.all.length}', 'Matches'),
              ],
            ),
          ),
        ],
      ),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: Image.asset(
            LiveUi.shuttle,
            fit: BoxFit.cover,
            alignment: Alignment.centerRight,
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.25),
                  Colors.black.withValues(alpha: 0.35),
                  LiveUi.dark.withValues(alpha: 0.92),
                ],
              ),
            ),
          ),
        ),
        _Constrained(wide: wide, child: content),
      ],
    );
  }

  static String _dateRange(DateTime a, DateTime b) {
    final s = a.toLocal();
    final e = b.toLocal();
    if (s.year == e.year && s.month == e.month) {
      if (s.day == e.day) return Fmt.date(s);
      return '${s.day} – ${Fmt.dateShort(e)} ${e.year}';
    }
    return '${Fmt.dateShort(s)} – ${Fmt.dateShort(e)} ${e.year}';
  }
}

class _HeroInfo extends StatelessWidget {
  final IconData icon;
  final String line1;
  final String? line2;

  const _HeroInfo({required this.icon, required this.line1, this.line2});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: Colors.white, size: 18),
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 220),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                line1,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
              if (line2 != null)
                Text(
                  line2!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatsStrip extends StatelessWidget {
  final List<(IconData, String, String)> items;

  const _StatsStrip({required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Container(width: 1, height: 30, color: Colors.white24),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(items[i].$1, color: Colors.white70, size: 18),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          items[i].$2,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          items[i].$3,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CompactHeader extends StatelessWidget {
  final Tournament tournament;
  final bool wide;
  final VoidCallback onShare;

  const _CompactHeader({
    required this.tournament,
    required this.wide,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    final venue = t.location.split(',').first.trim();
    return ColoredBox(
      color: LiveUi.page,
      child: _Constrained(
        wide: wide,
        child: Padding(
          padding: EdgeInsets.fromLTRB(wide ? 0 : 4, 10, wide ? 0 : 4, 6),
          child: Row(
            children: [
              IconButton(
                onPressed: () => _back(context),
                icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                color: LiveUi.ink,
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      t.name,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: LiveUi.ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        _Hero._dateRange(t.start, t.end),
                        if (venue.isNotEmpty) venue,
                      ].join('  •  '),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: LiveUi.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              ListenableBuilder(
                listenable: LivePrefs.instance,
                builder: (context, _) {
                  final liked = LivePrefs.instance.liked(t.id);
                  return PopupMenuButton<String>(
                    icon: Icon(Icons.more_horiz, color: LiveUi.ink),
                    onSelected: (v) {
                      switch (v) {
                        case 'share':
                          onShare();
                        case 'like':
                          LivePrefs.instance.toggleLike(t.id);
                        case 'page':
                          context.push('/tournament/${t.id}');
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'share',
                        child: Row(children: [
                          Icon(Icons.ios_share, size: 18),
                          SizedBox(width: 10),
                          Text('Share'),
                        ]),
                      ),
                      PopupMenuItem(
                        value: 'like',
                        child: Row(children: [
                          Icon(
                            liked ? Icons.favorite : Icons.favorite_border,
                            size: 18,
                            color: liked ? LiveUi.live : null,
                          ),
                          const SizedBox(width: 10),
                          Text(liked ? 'Unlike tournament' : 'Like tournament'),
                        ]),
                      ),
                      const PopupMenuItem(
                        value: 'page',
                        child: Row(children: [
                          Icon(Icons.info_outline, size: 18),
                          SizedBox(width: 10),
                          Text('Tournament details'),
                        ]),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  final LiveTab selected;
  final bool hasLive;
  final ValueChanged<LiveTab> onSelect;

  const _Tabs({
    required this.selected,
    required this.hasLive,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: LiveUi.page,
        border: Border(bottom: BorderSide(color: LiveUi.line)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            for (final tab in LiveTab.values)
              InkWell(
                onTap: () => onSelect(tab),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color:
                            tab == selected ? LiveUi.ink : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Text(
                        tab.label,
                        style: TextStyle(
                          color: tab == selected ? LiveUi.ink : LiveUi.muted,
                          fontWeight: tab == selected
                              ? FontWeight.w800
                              : FontWeight.w500,
                          fontSize: 13.5,
                        ),
                      ),
                      if (tab == LiveTab.live && hasLive) ...[
                        const SizedBox(width: 3),
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: const BoxDecoration(
                            color: LiveUi.live,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  final DateTime day;
  final int index;
  final bool selected;
  final VoidCallback onTap;

  const _DayChip({
    required this.day,
    required this.index,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? LiveUi.dark : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? LiveUi.dark : LiveUi.line),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              Fmt.dateShort(day),
              style: TextStyle(
                color: selected ? Colors.white : LiveUi.ink,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Day ${index + 1}',
              style: TextStyle(
                color: selected ? Colors.white70 : LiveUi.muted,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ cards

class _WhiteCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  const _WhiteCard({
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: LiveUi.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: LiveUi.line),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  final String text;

  const _EmptyCard(this.text);

  @override
  Widget build(BuildContext context) {
    return _WhiteCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Text(
        text,
        style: TextStyle(color: LiveUi.muted, height: 1.4),
      ),
    );
  }
}

String? _umpireCallLabel(LiveMatch m) {
  if (m.playSuspended) return 'Play suspended';
  if (m.timeoutActive) {
    final left = m.timeoutRemainingSeconds;
    final clock = '${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}';
    final label = m.timeoutLabel.trim().isEmpty ? 'Timeout' : m.timeoutLabel;
    return '$label · $clock';
  }
  final notice = m.noticeText.trim();
  if (notice.isNotEmpty &&
      m.noticeAt != null &&
      DateTime.now().difference(m.noticeAt!) < const Duration(minutes: 3)) {
    return notice;
  }
  if (m.lastSanction.trim().isNotEmpty) return 'Sanction · ${m.lastSanction}';
  return null;
}

class _UmpireCallChip extends StatelessWidget {
  final String label;

  const _UmpireCallChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFFB7185).withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
        border:
            Border.all(color: const Color(0xFFFB7185).withValues(alpha: 0.55)),
      ),
      child: Text(
        label,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Color(0xFFFB7185),
          fontWeight: FontWeight.w800,
          fontSize: 11.5,
        ),
      ),
    );
  }
}

class _LiveMatchCard extends StatelessWidget {
  final LiveMatch match;

  const _LiveMatchCard({required this.match});

  @override
  Widget build(BuildContext context) {
    final m = match;
    final games = LiveUi.games(m);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: LiveUi.darkCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => openMatchScoreboard(context, m.id),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 112,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(LiveUi.arena, fit: BoxFit.cover),
                        const Positioned(
                          left: 8,
                          top: 8,
                          child: LiveBadge(),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Text(
                                m.court.isEmpty ? 'Court' : m.court,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                              const Spacer(),
                              Flexible(
                                child: Text(
                                  LiveUi.matchLabel(m),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _DarkSideRow(
                            match: m,
                            side: m.teamA,
                            scores: [for (final g in games) g.$1],
                          ),
                          const SizedBox(height: 10),
                          _DarkSideRow(
                            match: m,
                            side: m.teamB,
                            scores: [for (final g in games) g.$2],
                          ),
                          if (_umpireCallLabel(m) != null) ...[
                            const SizedBox(height: 8),
                            _UmpireCallChip(label: _umpireCallLabel(m)!),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => openMatchScoreboard(context, m.id),
                    style: FilledButton.styleFrom(
                      backgroundColor: LiveUi.cream,
                      foregroundColor: LiveUi.creamInk,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: Container(
                      width: 22,
                      height: 22,
                      decoration: const BoxDecoration(
                        color: LiveUi.creamInk,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.play_arrow,
                          color: LiveUi.cream, size: 16),
                    ),
                    label: const Text(
                      'Watch Live',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DarkSideRow extends StatelessWidget {
  final LiveMatch match;
  final String side;
  final List<int> scores;

  const _DarkSideRow({
    required this.match,
    required this.side,
    required this.scores,
  });

  @override
  Widget build(BuildContext context) {
    final note = LiveUi.sideNote(match, side);
    return Row(
      children: [
        SideAvatar(side: side, size: 28, onDark: true),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                LiveUi.sideLabel(side),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              if (note != null)
                Text(
                  note,
                  style: const TextStyle(color: Colors.white54, fontSize: 10.5),
                ),
            ],
          ),
        ),
        for (var i = 0; i < scores.length; i++)
          SizedBox(
            width: 26,
            child: Text(
              '${scores[i]}',
              textAlign: TextAlign.right,
              style: TextStyle(
                color: i == scores.length - 1 &&
                        match.status == LiveMatchStatus.live
                    ? const Color(0xFF5BE49B)
                    : Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 14,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
      ],
    );
  }
}

class _LightSideRow extends StatelessWidget {
  final LiveMatch match;
  final String side;
  final List<int> scores;
  final bool winner;

  const _LightSideRow({
    required this.match,
    required this.side,
    this.scores = const [],
    this.winner = false,
  });

  @override
  Widget build(BuildContext context) {
    final note = LiveUi.sideNote(match, side);
    return Row(
      children: [
        SideAvatar(side: side, size: 28),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                LiveUi.sideLabel(side),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: LiveUi.ink,
                  fontWeight: winner ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              if (note != null)
                Text(
                  note,
                  style: TextStyle(color: LiveUi.muted, fontSize: 10.5),
                ),
            ],
          ),
        ),
        for (final s in scores)
          SizedBox(
            width: 26,
            child: Text(
              '$s',
              textAlign: TextAlign.right,
              style: TextStyle(
                color: winner ? LiveUi.ink : LiveUi.muted,
                fontWeight: winner ? FontWeight.w800 : FontWeight.w600,
                fontSize: 14,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
      ],
    );
  }
}

class _UpcomingRow extends StatelessWidget {
  final LiveMatch match;

  const _UpcomingRow({required this.match});

  @override
  Widget build(BuildContext context) {
    final m = match;
    return _WhiteCard(
      onTap: () => openMatchScoreboard(context, m.id),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 76,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    LiveUi.time(m.startTime),
                    style: TextStyle(
                      color: LiveUi.ink,
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    m.court.isEmpty ? 'Court TBA' : m.court,
                    style: TextStyle(color: LiveUi.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            VerticalDivider(width: 18, color: LiveUi.line),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    LiveUi.matchLabel(m),
                    style: TextStyle(
                      color: LiveUi.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _LightSideRow(match: m, side: m.teamA),
                  const SizedBox(height: 8),
                  _LightSideRow(match: m, side: m.teamB),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Center(child: MatchAlertButton(match: m)),
          ],
        ),
      ),
    );
  }
}

class _ScheduleLiveRow extends StatelessWidget {
  final LiveMatch match;

  const _ScheduleLiveRow({required this.match});

  @override
  Widget build(BuildContext context) {
    final m = match;
    final games = LiveUi.games(m);
    return _WhiteCard(
      onTap: () => openMatchScoreboard(context, m.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const LiveBadge(small: true),
              const SizedBox(width: 8),
              Text(
                m.court.isEmpty
                    ? (m.isCricketMatch ? 'Pitch' : 'Court')
                    : m.court,
                style: TextStyle(color: LiveUi.muted, fontSize: 12),
              ),
              const Spacer(),
              Text(
                LiveUi.matchLabel(m),
                style: TextStyle(
                  color: LiveUi.ink,
                  fontWeight: FontWeight.w700,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (m.isCricketMatch) ...[
            Text(
              '${m.teamA} vs ${m.teamB}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              LiveUi.cricketScoreLine(m),
              style: TextStyle(color: LiveUi.muted, fontSize: 13),
            ),
          ] else ...[
            _LightSideRow(
              match: m,
              side: m.teamA,
              scores: [for (final g in games) g.$1],
            ),
            const SizedBox(height: 8),
            _LightSideRow(
              match: m,
              side: m.teamB,
              scores: [for (final g in games) g.$2],
            ),
          ],
        ],
      ),
    );
  }
}

class _CompletedRow extends StatelessWidget {
  final LiveMatch match;

  const _CompletedRow({required this.match});

  @override
  Widget build(BuildContext context) {
    final m = match;
    final games = LiveUi.games(m);
    final aWon = m.sideAWon;
    return _WhiteCard(
      onTap: () => openMatchScoreboard(context, m.id),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.court.isEmpty ? 'Court' : m.court,
                  style: TextStyle(
                    color: LiveUi.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  LiveUi.time(m.playedEndedAt ?? m.startTime),
                  style: TextStyle(color: LiveUi.muted, fontSize: 11),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        LiveUi.matchLabel(m),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: LiveUi.ink,
                          fontWeight: FontWeight.w700,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                    const StatusPill(label: 'COMPLETED'),
                  ],
                ),
                const SizedBox(height: 8),
                _LightSideRow(
                  match: m,
                  side: m.teamA,
                  scores: [for (final g in games) g.$1],
                  winner: aWon == true,
                ),
                const SizedBox(height: 8),
                _LightSideRow(
                  match: m,
                  side: m.teamB,
                  scores: [for (final g in games) g.$2],
                  winner: aWon == false,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right, color: LiveUi.muted),
        ],
      ),
    );
  }
}

class _CourtCard extends StatelessWidget {
  final String court;
  final LiveMatch? current;

  const _CourtCard({required this.court, required this.current});

  static String _surname(String side) {
    final names = LiveMatch.displayNamesOnSide(side);
    if (names.isEmpty) return 'TBD';
    return names.map((n) => n.trim().split(RegExp(r'\s+')).last).join('/');
  }

  @override
  Widget build(BuildContext context) {
    final m = current;
    final isLive = m?.status == LiveMatchStatus.live;
    return _WhiteCard(
      padding: const EdgeInsets.all(8),
      onTap: m == null ? null : () => openMatchScoreboard(context, m.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  court,
                  style: TextStyle(
                    color: LiveUi.ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
              ),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: isLive ? LiveUi.live : LiveUi.line,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    isLive ? LiveUi.arena : LiveUi.court,
                    fit: BoxFit.cover,
                  ),
                  if (isLive)
                    const Positioned(
                      left: 5,
                      top: 5,
                      child: LiveBadge(small: true),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (m == null)
            Text(
              'No match assigned',
              style: TextStyle(color: LiveUi.muted, fontSize: 11.5),
            )
          else ...[
            Text(
              LiveUi.matchLabel(m),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: LiveUi.ink,
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${_surname(m.teamA)} vs ${_surname(m.teamB)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: LiveUi.muted, fontSize: 11),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    isLive
                        ? '${m.liveSetsA} - ${m.liveSetsB}'
                        : LiveUi.startsIn(m.startTime),
                    style: TextStyle(
                      color: LiveUi.ink,
                      fontWeight: isLive ? FontWeight.w800 : FontWeight.w500,
                      fontSize: isLive ? 14 : 11,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right, size: 18, color: LiveUi.muted),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
