import 'dart:async';

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../services/analytics_service.dart';
import '../services/live_backend.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/open_url.dart';
import '../utils/share_link.dart';
import '../utils/tournament_whatsapp_share.dart';
import '../utils/venue_maps.dart';
import '../utils/tournament_covers.dart';
import '../utils/tournament_rules_text.dart';
import '../pages/host_profile_page.dart';
import 'app_shell.dart';
import 'live_ui.dart';
import 'venue_photo_strip.dart';
import 'registration_flow_sheet.dart';
import 'host_chat.dart';
import 'sign_in_dialog.dart';

const _inkFill = Color(0xFF111111);
Color get _ink => AppColors.pick(const Color(0xFF111111), AppColors.textPrimary);
const _heroBg = Color(0xFF000000);
const _green = Color(0xFF111111);
const _cream = Color(0xFFFFFFFF);
const _creamInk = Color(0xFF111111);
Color get _muted => AppColors.pick(const Color(0xFF6B7280), AppColors.textSecondary);
/// Body copy. The light-mode gray is invisible on the dark surface.
Color get _body => AppColors.pick(const Color(0xFF3F3F46), AppColors.textPrimary);
Color get _line => AppColors.pick(const Color(0xFFE6E4DE), AppColors.divider);


final Set<String> _savedTournamentIds = {};

enum _PageTab {
  overview,
  draws,
  liveScores,
  players,
  categories,
  schedule,
  organiser,
}

enum _CatFilter { all, singles, doubles, mixed, veterans, juniors }

/// Public tournament page — the phone layout from the sports1 mockups,
/// filled with this tournament's own details.
class TournamentPublicPage extends StatefulWidget {
  final Tournament tournament;

  /// Opens the organiser section (`?tab=organiser`).
  final bool openOrganiser;

  const TournamentPublicPage({
    super.key,
    required this.tournament,
    this.openOrganiser = false,
  });

  @override
  State<TournamentPublicPage> createState() => _TournamentPublicPageState();
}

class _TournamentPublicPageState extends State<TournamentPublicPage> {
  _PageTab _tab = _PageTab.overview;

  Tournament get t => widget.tournament;

  @override
  void initState() {
    super.initState();
    if (widget.openOrganiser) _tab = _PageTab.organiser;
  }

  bool get _saved => _savedTournamentIds.contains(t.id);

  /// Phones keep the app column. iPad and laptop use the full website width.
  static const _websiteFrom = 760.0;

  bool _isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= _websiteFrom;

  @override
  Widget build(BuildContext context) {
    final wide = _isWide(context);
    final page = ColoredBox(
      color: AppColors.surface,
      child: Column(
        children: [
          Expanded(child: _scroll(wide)),
          ListenableBuilder(
            listenable: AppState.instance,
            builder: (context, _) => _RegisterBar(
              tournament: t,
              onPressed: _onRegister,
              onWithdraw: _onWithdraw,
            ),
          ),
        ],
      ),
    );
    if (wide) return page;
    return ColoredBox(
      color: const Color(0xFFE4E2DC),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: page,
        ),
      ),
    );
  }

  Widget _scroll(bool wide) {
    final pad = wide ? 28.0 : 16.0;
    Widget constrained(Widget child) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: child,
            ),
          ),
        );
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _hero(wide),
        const SizedBox(height: 14),
        constrained(_statCards(wide)),
        const SizedBox(height: 14),
        _tabs(wide),
        constrained(
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 32),
            child: _tabBody(wide),
          ),
        ),
      ],
    );
  }

  Widget _hero(bool wide) {
    final imageHeight = wide ? 440.0 : 300.0;
    final chips = [
      for (final f in _filtersFor(t))
        if (f != _CatFilter.all) _filterLabel(f),
    ];
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _topActions(),
        SizedBox(height: imageHeight * (wide ? 0.42 : 0.3)),
        Text(
          t.name,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: wide ? 40 : 24,
            height: 1.15,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.3,
            shadows: const [Shadow(color: Colors.black45, blurRadius: 10)],
          ),
        ),
        const SizedBox(height: 14),
        _meta(Icons.calendar_month_outlined, Fmt.range(t.start, t.end)),
        const SizedBox(height: 8),
        _meta(Icons.location_on, t.location),
        if (chips.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final c in chips) _HeroChip(c)],
          ),
        ],
        const SizedBox(height: 18),
        SizedBox(
          width: wide ? 320 : double.infinity,
          child: _StatusButton(
            tournament: t,
            onPressed: _ctaEnabled(t) ? _onRegister : null,
          ),
        ),
        if (t.status != TournamentStatus.draft) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: wide ? 320 : double.infinity,
            child: FilledButton.icon(
              onPressed: () => shareCompletedTournament(t),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF25D366),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const FaIcon(FontAwesomeIcons.whatsapp, size: 18),
              label: const Text(
                'Share on WhatsApp',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ],
    );
    return ColoredBox(
      color: _heroBg,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: imageHeight,
            child: _bannerImage(),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: imageHeight + 1,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x55000000), Color(0x00000000), _heroBg],
                  stops: [0, 0.35, 1],
                ),
              ),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                    wide ? 28 : 16, 4, wide ? 28 : 16, wide ? 32 : 22),
                child: content,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _topActions() {
    return Row(
      children: [
        _roundIcon(Icons.arrow_back, _back),
        const Spacer(),
        _roundIcon(Icons.share_outlined, _share),
        _roundIcon(
            _saved ? Icons.bookmark : Icons.bookmark_border, _toggleSave),
      ],
    );
  }

  Widget _roundIcon(IconData icon, VoidCallback onTap) {
    return IconButton(
      onPressed: onTap,
      style: IconButton.styleFrom(backgroundColor: const Color(0x33000000)),
      icon: Icon(icon, color: Colors.white, size: 20),
    );
  }

  Widget _meta(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 17, color: Colors.white),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _statCards(bool wide) {
    final fees = {for (final c in t.categories) t.feeFor(c)}.toList()..sort();
    final paid = fees.where((n) => n > 0).toList();
    final String fee;
    final String feeNote;
    if (paid.isEmpty) {
      fee = 'Free';
      feeNote = 'Entry Fee';
    } else if (fees.length == 1) {
      fee = _inr(paid.first);
      feeNote = 'Entry Fee\n(per entry)';
    } else {
      fee = '${_inr(paid.first)}+';
      feeNote = 'Entry Fee\n(from)';
    }
    final cards = [
      _StatCard(
        icon: Icons.paid_outlined,
        value: fee,
        label: feeNote,
      ),
      _StatCard(
        icon: Icons.category_outlined,
        value: '${t.categories.length}',
        label: t.categories.length == 1 ? 'Category' : 'Categories',
      ),
    ];
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) SizedBox(width: wide ? 14 : 10),
            Expanded(child: cards[i]),
          ],
        ],
      ),
    );
  }

  Widget _tabs(bool wide) {
    const labels = {
      _PageTab.overview: 'Overview',
      _PageTab.draws: 'Draws',
      _PageTab.liveScores: 'Live Scores',
      _PageTab.players: 'Players',
      _PageTab.categories: 'Categories',
      _PageTab.schedule: 'Schedule',
      _PageTab.organiser: 'Organiser',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: _line)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: wide ? 20 : 4),
              child: Row(
                children: [
                  for (final tab in _visibleTabs)
                    InkWell(
                      onTap: () => _selectTab(tab),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: _tab == tab ? _green : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                        ),
                        child: Text(
                          labels[tab]!,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight:
                                _tab == tab ? FontWeight.w800 : FontWeight.w600,
                            color: _tab == tab ? _ink : _muted,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Categories are for choosing what to enter, so they go once play starts.
  bool get _showCategories =>
      t.status != TournamentStatus.live &&
      t.status != TournamentStatus.completed;

  List<_PageTab> get _visibleTabs => [
        for (final tab in _PageTab.values)
          if (tab != _PageTab.categories || _showCategories) tab,
      ];

  void _selectTab(_PageTab tab) {
    switch (tab) {
      case _PageTab.draws:
        _openBoard();
      case _PageTab.liveScores:
        context.go('/live/${t.id}');
      case _PageTab.players:
        context.go('/tournament/${t.id}?tab=teams');
      default:
        setState(() => _tab = tab);
    }
  }

  Widget _tabBody(bool wide) {
    return switch (_tab) {
      _PageTab.categories when _showCategories =>
        _categoryGrid(onTap: _openPicker, columns: wide ? 4 : 2),
      _PageTab.schedule => _schedule(),
      _PageTab.organiser => _organiserAbout(),
      _ => _overview(wide),
    };
  }

  Widget _overview(bool wide) {
    final about = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _aboutColumn(),
        const SizedBox(height: 22),
        _venueSummary(),
        if (t.venueImageUrls.isNotEmpty) _venuePhotos(wide),
        if (organiserRuleLines(t.rules).isNotEmpty) ...[
          const SizedBox(height: 22),
          _rules(),
        ],
      ],
    );
    if (wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 5, child: about),
              const SizedBox(width: 36),
              Expanded(flex: 4, child: _categoryList()),
            ],
          ),
          const SizedBox(height: 36),
          _organiserAbout(),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        about,
        const SizedBox(height: 28),
        _categoryList(),
        const SizedBox(height: 28),
        _organiserAbout(),
      ],
    );
  }

  Widget _aboutColumn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'About the Tournament',
          style: TextStyle(
            color: _ink,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _aboutText(t),
          style: TextStyle(
            fontSize: 14.5,
            height: 1.5,
            color: _body,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _venueSummary() {
    final parts = t.location.split(',');
    final title = parts.first.trim().isEmpty ? t.location : parts.first.trim();
    final rest = parts.length > 1 ? parts.sublist(1).join(',').trim() : '';
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () =>
          openUrl(VenueMaps.resolve(location: t.location, mapsUrl: t.mapsUrl)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(Icons.location_on, color: _ink, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Venue',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    style: TextStyle(
                      color: _body,
                      fontSize: 14,
                      height: 1.4,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (rest.isNotEmpty)
                    Text(
                      rest,
                      style: TextStyle(
                        color: _body,
                        fontSize: 14,
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
            ),
            Icon(Icons.directions_outlined, color: _muted, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _categoryList() {
    final user = AppState.instance.currentUser;
    final isOrganizer = user != null && user.id == t.organizerId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_showCategories) ...[
          const _SectionLabel('Tournament categories'),
          if (t.categories.isEmpty)
            Text(
                'Categories will appear here once the organizer adds them.',
                style: TextStyle(color: _muted))
          else
            for (final category in t.categories) ...[
              _CategoryRow(
                tournament: t,
                category: category,
                fee: t.feeFor(category),
                onTap: () => _openPicker(initial: category),
              ),
              Divider(height: 1, color: _line),
            ],
          const SizedBox(height: 8),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: _openBoard,
            child: const Text('Scores, draws & standings'),
          ),
        ),
        if (isOrganizer)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => context.go('/organizer/manage/${t.id}'),
              child: const Text('Manage tournament'),
            ),
          ),
      ],
    );
  }

  Widget _categoryGrid({
    required void Function({LeaderboardCategory? initial}) onTap,
    int columns = 2,
  }) {
    final groups = _groupCategories(t.categories, _CatFilter.all);
    if (groups.isEmpty) {
      return Text('No categories yet.', style: TextStyle(color: _muted));
    }
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final userId = AppState.instance.currentUser?.id;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final group in groups) ...[
              _SectionLabel(group.title),
              GridView.count(
                crossAxisCount: columns,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.05,
                children: [
                  for (final category in group.categories)
                    Builder(builder: (context) {
                      final already = userId != null &&
                          AppState.instance.isRegisteredInCategory(
                            t.id,
                            userId,
                            category,
                          );
                      return _CategoryPhotoCard(
                        category: category,
                        fee: t.feeFor(category),
                        photo: TournamentCovers.forCategory(category),
                        selected: already,
                        alreadyRegistered: already,
                        onTap: () => onTap(initial: category),
                      );
                    }),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ],
        );
      },
    );
  }

  Widget _schedule() {
    final rows = _scheduleRows(t);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionLabel('Schedule'),
        for (final row in rows) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 46,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${row.at.day}',
                        style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            height: 1),
                      ),
                      Text(
                        _month(row.at).toUpperCase(),
                        style: TextStyle(
                            fontSize: 11,
                            color: _muted,
                            fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Text(
                    row.title,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14.5),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  row.when,
                  style: TextStyle(
                      color: _muted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: _line),
        ],
      ],
    );
  }

  Widget _bannerImage({
    double? height,
    Alignment alignment = Alignment.center,
  }) {
    final banner = t.bannerImageUrl?.trim();
    if (banner != null && banner.isNotEmpty) {
      final image = HostedImage(
        source: banner,
        alignment: alignment,
        height: height,
        expand: height == null,
      );
      return image;
    }
    return Image.asset(
      TournamentCovers.forTournament(t.id),
      height: height,
      fit: BoxFit.cover,
      alignment: alignment,
      errorBuilder: (_, __, ___) => const ColoredBox(color: _inkFill),
    );
  }

  Widget _venuePhotos(bool wide) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: VenuePhotoStrip(
        urls: t.venueImageUrls,
        height: wide ? 220 : 150,
        fallbackAsset: TournamentCovers.forTournament(t.id),
      ),
    );
  }

  Widget _rules() {
    final lines = _ruleLines(t);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionLabel('Rules & guidelines'),
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Icon(Icons.circle, size: 6, color: _ink),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(line,
                      style: TextStyle(
                          color: _body,
                          fontSize: 14,
                          height: 1.35,
                          fontWeight: FontWeight.w500)),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _organiserAbout() {
    return _OrganiserAbout(
      tournament: t,
      onContact: _contactOrganiser,
    );
  }

  Future<void> _openPicker({LeaderboardCategory? initial}) async {
    if (!t.acceptsRegistration) return;
    if (AppState.instance.currentUser == null) {
      final signedIn = await showContinueWithGoogleDialog(context);
      if (!signedIn || !mounted) return;
    }
    // Image multi-select first, then details, then review before Pay.
    final chosen = await CategoryPickerSheet.show(
      context,
      t,
      initial: initial,
    );
    if (chosen == null || chosen.isEmpty || !mounted) return;
    await RegistrationFlow.show(
      context,
      t,
      categories: chosen,
      onReviseCategories: (current) => CategoryPickerSheet.show(
        context,
        t,
        initiallySelected: current,
      ),
    );
  }

  void _onRegister() {
    if (t.acceptsRegistration) {
      unawaited(AnalyticsService.instance.logRegisterClick(
        tournamentId: t.id,
        tournamentName: t.name,
        source: 'tournament_page',
      ));
      _openPicker();
      return;
    }
    if (t.status == TournamentStatus.live) {
      context.go('/live/${t.id}');
      return;
    }
    if (t.status == TournamentStatus.completed) _openBoard();
  }

  Future<void> _onWithdraw() async {
    final state = AppState.instance;
    final user = state.currentUser;
    if (user == null) {
      final signedIn = await showContinueWithGoogleDialog(context);
      if (!signedIn || !mounted) return;
    }
    final regs = state.registrations
        .where(
          (r) =>
              r.tournamentId == t.id &&
              r.userId == state.currentUser?.id &&
              state.canWithdraw(r),
        )
        .toList();
    if (regs.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Withdrawal is closed for this tournament.'),
        ),
      );
      return;
    }
    Registration? chosen = regs.length == 1 ? regs.first : null;
    if (chosen == null && mounted) {
      chosen = await showModalBottomSheet<Registration>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Text(
                  'Withdraw from which category?',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
              for (final r in regs)
                ListTile(
                  title: Text(r.category.label),
                  subtitle: Text(
                    'Withdraw by ${Fmt.dateTime(state.withdrawDeadline(r)!)}',
                  ),
                  onTap: () => Navigator.of(ctx).pop(r),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    }
    if (chosen == null || !mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Withdraw from tournament?'),
        content: Text(
          'You will be removed from ${chosen!.category.label} in ${t.name}. '
          'The organiser will be notified by email.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep registration'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.live),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Withdraw'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final error = await state.withdrawRegistration(chosen);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error ??
              'Withdrawn from ${chosen.category.label}. Organiser notified.',
        ),
      ),
    );
  }

  void _openBoard() {
    final tab = switch (t.format) {
      TournamentFormat.knockout || TournamentFormat.multistage => 'bracket',
      TournamentFormat.league || TournamentFormat.roundRobin => 'standing',
    };
    final category =
        t.categories.isEmpty ? '' : '&category=${t.categories.first.name}';
    context.go('/tournament/${t.id}?tab=$tab$category');
  }

  void _back() => AppBackButton.goBack(context);

  Future<void> _share() async {
    if (t.status != TournamentStatus.draft) {
      shareCompletedTournament(t);
      return;
    }
    await Clipboard.setData(ClipboardData(text: ShareLink.tournament(t.id)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Tournament link copied')),
    );
  }

  void _toggleSave() {
    setState(() {
      if (!_savedTournamentIds.add(t.id)) _savedTournamentIds.remove(t.id);
    });
  }

  Future<void> _contactOrganiser() async {
    if (AppState.instance.currentUser == null) {
      final signedIn = await showContinueWithGoogleDialog(context);
      if (!signedIn || !mounted) return;
    }
    final user = AppState.instance.currentUser;
    if (user == null || !mounted) return;
    if (user.id == t.organizerId) {
      context.go('/organizer/manage/${t.id}?inbox=1');
      return;
    }
    if (!AppState.instance.isRegistered(t.id, user.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Register for this tournament to message the organiser.',
          ),
        ),
      );
      return;
    }
    await showHostChat(
      context,
      tournament: t,
      playerId: user.id,
      playerName: user.name,
      asOrganizer: false,
    );
  }
}

class _OrganiserAbout extends StatefulWidget {
  final Tournament tournament;
  final VoidCallback onContact;

  const _OrganiserAbout({
    required this.tournament,
    required this.onContact,
  });

  @override
  State<_OrganiserAbout> createState() => _OrganiserAboutState();
}

class _OrganiserAboutState extends State<_OrganiserAbout> {
  Stream<bool>? _unread;

  @override
  void initState() {
    super.initState();
    final user = AppState.instance.currentUser;
    if (user == null || user.id == widget.tournament.organizerId) return;
    _unread = LiveBackend.instance.watchHostUnreadForPlayer(
      tournamentId: widget.tournament.id,
      playerId: user.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tournament = widget.tournament;
    final name = tournament.organizerName.trim().isEmpty
        ? 'The organiser'
        : tournament.organizerName.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionLabel('About the organiser'),
        HostOrganiserTile(
          organizerId: tournament.organizerId,
          organizerName: tournament.organizerName,
        ),
        const SizedBox(height: 12),
        Text(
          '$name runs ${tournament.name}. Send a message on sports1 if you '
          'have a question about your entry, the venue, or the schedule.',
          style: TextStyle(
            fontSize: 14.5,
            height: 1.45,
            color: _body,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'The organiser replies when they are available.',
          style: TextStyle(
            color: _muted,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 14),
        StreamBuilder<bool>(
          stream: _unread,
          builder: (context, snap) {
            final unread = snap.data == true;
            return _BeigeButton(
              label: unread ? 'New reply from organiser' : 'Contact organiser',
              onPressed: widget.onContact,
            );
          },
        ),
      ],
    );
  }
}

class _RegisterBar extends StatelessWidget {
  final Tournament tournament;
  final VoidCallback onPressed;
  final VoidCallback onWithdraw;

  const _RegisterBar({
    required this.tournament,
    required this.onPressed,
    required this.onWithdraw,
  });

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final user = state.currentUser;
    final canWithdraw = user != null &&
        state.registrations.any(
          (r) =>
              r.tournamentId == tournament.id &&
              r.userId == user.id &&
              state.canWithdraw(r),
        );
    final enabled = _ctaEnabled(tournament);
    return Material(
      color: AppColors.surface,
      elevation: 12,
      shadowColor: Colors.black26,
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.buttonBg,
                        foregroundColor: AppColors.buttonFg,
                        disabledBackgroundColor: const Color(0xFFE7E5E4),
                        disabledForegroundColor: _muted,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: enabled ? onPressed : null,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _ctaLabel(tournament),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          if (enabled) ...[
                            const SizedBox(width: 8),
                            const Icon(Icons.arrow_forward, size: 20),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (canWithdraw) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: OutlinedButton.icon(
                        onPressed: onWithdraw,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.live,
                          side: const BorderSide(color: AppColors.live),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.logout, size: 18),
                        label: const Text(
                          'Withdraw from Tournament',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  final String label;

  const _HeroChip(this.label);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Registration state as a big green pill under the hero details.
class _StatusButton extends StatelessWidget {
  final Tournament tournament;
  final VoidCallback? onPressed;

  const _StatusButton({required this.tournament, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    final (label, icon, active) = switch (t.status) {
      TournamentStatus.upcoming when t.acceptsRegistration => (
          'Registration Open',
          Icons.verified_user_outlined,
          true,
        ),
      TournamentStatus.upcoming => (
          'Registration Closed',
          Icons.lock_outline,
          false,
        ),
      TournamentStatus.live => ('Live Now', Icons.sensors, true),
      TournamentStatus.completed => (
          'Tournament Completed',
          Icons.emoji_events_outlined,
          false,
        ),
      TournamentStatus.draft => ('Opening Soon', Icons.schedule, false),
    };
    final live = t.status == TournamentStatus.live;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          height: 50,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: active && !live
                ? const LinearGradient(
                    colors: [Color(0xFF4CC75E), Color(0xFF2F9E46)],
                  )
                : null,
            color: live
                ? LiveUi.live
                : (active ? null : Colors.white.withValues(alpha: 0.16)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (live)
                const LiveDot(size: 9)
              else
                Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _StatCard({
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: _ink),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: _ink,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: _muted,
              fontSize: 12.5,
              height: 1.3,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _inkFill : AppColors.surface,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? _inkFill : _line),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : _ink,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 6),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          color: _muted,
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _BeigeButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const _BeigeButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: onPressed == null ? const Color(0xFFD6D3D1) : _cream,
          foregroundColor: _creamInk,
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        onPressed: onPressed,
        child: Text(label,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  final Tournament tournament;
  final LeaderboardCategory category;
  final int fee;
  final VoidCallback onTap;

  const _CategoryRow({
    required this.tournament,
    required this.category,
    required this.fee,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tone = _tone(category);
    final left =
        AppState.instance.categorySlotsLeft(tournament.id, category);
    final slotsLabel = left > 0
        ? null
        : (tournament.waitlistEnabled ? 'Full · waitlist open' : 'Full');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration:
                  BoxDecoration(color: tone.color, shape: BoxShape.circle),
              child: Icon(tone.icon, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(category.kind.label,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(
                    slotsLabel == null
                        ? _levelLine(category)
                        : '${_levelLine(category)} · $slotsLabel',
                    style: TextStyle(
                        color: _muted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            Text(_inr(fee),
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ],
        ),
      ),
    );
  }
}

class _CategoryPhotoCard extends StatelessWidget {
  final LeaderboardCategory category;
  final int fee;
  final String photo;
  final bool selected;
  final bool alreadyRegistered;
  final VoidCallback? onTap;

  const _CategoryPhotoCard({
    required this.category,
    required this.fee,
    required this.photo,
    required this.selected,
    this.alreadyRegistered = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tone = _tone(category);
    final checked = selected || alreadyRegistered;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: checked ? const Color(0xFFE4C98A) : Colors.transparent,
                width: 2),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  photo,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      const ColoredBox(color: Color(0xFF1C1917)),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x22000000), Color(0xD0101010)],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                                color: tone.color, shape: BoxShape.circle),
                            child:
                                Icon(tone.icon, color: Colors.white, size: 16),
                          ),
                          const Spacer(),
                          Icon(
                            checked
                                ? Icons.check_circle
                                : Icons.circle_outlined,
                            color: checked
                                ? const Color(0xFFE4C98A)
                                : Colors.white70,
                            size: 20,
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        category.kind.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5),
                      ),
                      Text(
                        _levelLine(category),
                        style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        alreadyRegistered ? 'Already registered' : _inr(fee),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: alreadyRegistered
                                ? const Color(0xFFE4C98A)
                                : Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: alreadyRegistered ? 12 : 14),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Category picker from the mockup. Continue returns the chosen categories.
class CategoryPickerSheet extends StatefulWidget {
  final Tournament tournament;
  final LeaderboardCategory? initial;
  final List<LeaderboardCategory> initiallySelected;

  const CategoryPickerSheet({
    super.key,
    required this.tournament,
    this.initial,
    this.initiallySelected = const [],
  });

  static Future<List<LeaderboardCategory>?> show(
    BuildContext context,
    Tournament tournament, {
    LeaderboardCategory? initial,
    List<LeaderboardCategory>? initiallySelected,
  }) {
    final sheet = CategoryPickerSheet(
      tournament: tournament,
      initial: initial,
      initiallySelected: initiallySelected ?? const [],
    );
    final wide = MediaQuery.sizeOf(context).width >= 760;
    if (wide) {
      return showDialog<List<LeaderboardCategory>>(
        context: context,
        builder: (context) => Dialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
          backgroundColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: sheet,
          ),
        ),
      );
    }
    return showModalBottomSheet<List<LeaderboardCategory>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => sheet,
    );
  }

  @override
  State<CategoryPickerSheet> createState() => _CategoryPickerSheetState();
}

class _CategoryPickerSheetState extends State<CategoryPickerSheet> {
  _CatFilter _filter = _CatFilter.all;
  final Set<LeaderboardCategory> _selected = {};
  final Set<LeaderboardCategory> _alreadyRegistered = {};

  @override
  void initState() {
    super.initState();
    final userId = AppState.instance.currentUser?.id;
    if (userId != null) {
      for (final category in widget.tournament.categories) {
        if (AppState.instance
            .isRegisteredInCategory(widget.tournament.id, userId, category)) {
          _alreadyRegistered.add(category);
          _selected.add(category);
        }
      }
    }
    for (final category in widget.initiallySelected) {
      if (widget.tournament.categories.contains(category)) {
        _selected.add(category);
      }
    }
    final initial = widget.initial;
    if (initial != null && widget.tournament.categories.contains(initial)) {
      _selected.add(initial);
    }
  }

  Set<LeaderboardCategory> get _newSelected =>
      _selected.difference(_alreadyRegistered);

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 760;
    final height =
        wide ? (size.height * 0.82).clamp(520.0, 760.0) : size.height * 0.92;
    final columns = wide ? 3 : 2;
    final groups = _groupCategories(widget.tournament.categories, _filter);
    final filters = _filtersFor(widget.tournament);
    final names = widget.tournament.categories
        .where(_newSelected.contains)
        .map(_cardCaption)
        .join(', ');
    return Align(
      alignment: wide ? Alignment.center : Alignment.bottomCenter,
      child: Material(
        color: AppColors.surface,
        borderRadius: wide
            ? BorderRadius.circular(20)
            : const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: height,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 8, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Select Category',
                        style: TextStyle(
                            fontSize: 22, fontWeight: FontWeight.w900),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 44,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      for (final filter in filters)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: _FilterPill(
                            label: _filterLabel(filter),
                            selected: _filter == filter,
                            onTap: () => setState(() => _filter = filter),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: groups.isEmpty
                    ? Center(
                        child: Text('No categories in this group',
                            style: TextStyle(color: _muted)))
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        children: [
                          for (final group in groups) ...[
                            _SectionLabel(group.title),
                            GridView.count(
                              crossAxisCount: columns,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                              childAspectRatio: 1.05,
                              children: [
                                for (final category in group.categories)
                                  _CategoryPhotoCard(
                                    category: category,
                                    fee: widget.tournament.feeFor(category),
                                    photo:
                                        TournamentCovers.forCategory(category),
                                    selected: _selected.contains(category),
                                    alreadyRegistered:
                                        _alreadyRegistered.contains(category),
                                    onTap: _alreadyRegistered.contains(category)
                                        ? null
                                        : () => _toggle(category),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
              ),
              _pickerBar(names),
            ],
          ),
        ),
      ),
    );
  }

  void _toggle(LeaderboardCategory category) {
    if (_alreadyRegistered.contains(category)) return;
    setState(() {
      if (!_selected.add(category)) _selected.remove(category);
    });
  }

  Widget _pickerBar(String names) {
    final newCount = _newSelected.length;
    final alreadyCount = _alreadyRegistered.length;
    final open = widget.tournament.acceptsRegistration;
    final allDone = alreadyCount > 0 &&
        alreadyCount >= widget.tournament.categories.length;
    final canContinue = open && newCount > 0;
    final title = allDone
        ? 'Registered in all categories'
        : newCount == 0 && alreadyCount > 0
            ? '$alreadyCount already registered'
            : newCount == 1
                ? '1 new category selected'
                : '$newCount new categories selected';
    final subtitle = !open
        ? 'Registration is closed'
        : allDone
            ? 'No more events to add'
            : newCount == 0 && alreadyCount > 0
                ? 'Tick another category to continue'
                : names.isEmpty
                    ? 'Choose a category'
                    : names;
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        decoration:
            BoxDecoration(color: _inkFill, borderRadius: BorderRadius.circular(18)),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              style: TextButton.styleFrom(
                backgroundColor: canContinue ? _cream : const Color(0xFF44403C),
                foregroundColor: canContinue ? _creamInk : Colors.white54,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: canContinue
                  ? () {
                      // Only return categories they still need to register for.
                      final ordered = widget.tournament.categories
                          .where(_newSelected.contains)
                          .toList();
                      Navigator.pop(context, ordered);
                    }
                  : null,
              child: const Text('Continue  →',
                  style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryGroup {
  final String title;
  final List<LeaderboardCategory> categories;

  const _CategoryGroup(this.title, this.categories);
}

class _ScheduleRow {
  final DateTime at;
  final String title;
  final String when;

  const _ScheduleRow(this.at, this.title, this.when);
}

List<_CategoryGroup> _groupCategories(
    List<LeaderboardCategory> categories, _CatFilter filter) {
  final visible = categories.where((c) => _matches(c, filter)).toList();
  final buckets = <String, List<LeaderboardCategory>>{};
  for (final category in visible) {
    final title = _sectionTitle(category, filter);
    buckets.putIfAbsent(title, () => []).add(category);
  }
  const order = [
    "MEN'S SINGLES",
    "WOMEN'S SINGLES",
    'BOYS SINGLES',
    'GIRLS SINGLES',
    'DOUBLES',
    'MIXED DOUBLES',
  ];
  final titles = buckets.keys.toList()
    ..sort((a, b) {
      final ia = order.indexOf(a);
      final ib = order.indexOf(b);
      return (ia < 0 ? 99 : ia).compareTo(ib < 0 ? 99 : ib);
    });
  return [
    for (final title in titles) _CategoryGroup(title, buckets[title]!),
  ];
}

bool _matches(LeaderboardCategory category, _CatFilter filter) {
  return switch (filter) {
    _CatFilter.all => true,
    _CatFilter.singles => !category.isDoubles,
    _CatFilter.doubles =>
      category.isDoubles && category.kind != CategoryEventKind.mixedDoubles,
    _CatFilter.mixed => category.kind == CategoryEventKind.mixedDoubles,
    _CatFilter.veterans => category.band.family == CategoryFamily.veteran,
    _CatFilter.juniors => category.band.family == CategoryFamily.junior,
  };
}

String _sectionTitle(LeaderboardCategory category, _CatFilter filter) {
  if (filter == _CatFilter.mixed) return 'MIXED DOUBLES';
  if (category.isDoubles &&
      filter != _CatFilter.veterans &&
      filter != _CatFilter.juniors) {
    return 'DOUBLES';
  }
  return category.kind.label.toUpperCase();
}

List<_CatFilter> _filtersFor(Tournament tournament) {
  final categories = tournament.categories;
  return [
    _CatFilter.all,
    if (categories.any((c) => !c.isDoubles)) _CatFilter.singles,
    if (categories
        .any((c) => c.isDoubles && c.kind != CategoryEventKind.mixedDoubles))
      _CatFilter.doubles,
    if (categories.any((c) => c.kind == CategoryEventKind.mixedDoubles))
      _CatFilter.mixed,
    if (categories.any((c) => c.band.family == CategoryFamily.veteran))
      _CatFilter.veterans,
    if (categories.any((c) => c.band.family == CategoryFamily.junior))
      _CatFilter.juniors,
  ];
}

String _filterLabel(_CatFilter filter) => switch (filter) {
      _CatFilter.all => 'All',
      _CatFilter.singles => 'Singles',
      _CatFilter.doubles => 'Doubles',
      _CatFilter.mixed => 'Mixed',
      _CatFilter.veterans => 'Veterans',
      _CatFilter.juniors => 'Juniors',
    };

String _levelLine(LeaderboardCategory category) =>
    switch (category.band.family) {
      CategoryFamily.open => 'Open',
      CategoryFamily.junior => 'Under ${category.band.age}',
      CategoryFamily.veteran => '${category.band.age}+',
    };

String _cardCaption(LeaderboardCategory category) =>
    '${category.kind.label} (${_levelLine(category)})';

({Color color, IconData icon}) _tone(LeaderboardCategory category) {
  final kind = category.kind;
  if (kind == CategoryEventKind.mixedDoubles) {
    return (color: AppColors.court, icon: Icons.people_alt);
  }
  if (kind == CategoryEventKind.womensSingles ||
      kind == CategoryEventKind.girlsSingles) {
    return (color: AppColors.court, icon: Icons.person);
  }
  if (kind == CategoryEventKind.womensDoubles ||
      kind == CategoryEventKind.girlsDoubles) {
    return (color: AppColors.court, icon: Icons.people_alt);
  }
  if (kind.isDoubles) {
    return (color: AppColors.court, icon: Icons.people_alt);
  }
  return (color: AppColors.court, icon: Icons.person);
}

String _inr(int rupees) {
  if (rupees <= 0) return 'Free';
  final digits = rupees.abs().toString();
  if (digits.length <= 3) return '₹$digits';
  final head = digits.substring(0, digits.length - 3);
  final tail = digits.substring(digits.length - 3);
  final buf = StringBuffer();
  final rem = head.length % 2;
  if (rem > 0) buf.write(head.substring(0, rem));
  for (var i = rem; i < head.length; i += 2) {
    if (buf.isNotEmpty) buf.write(',');
    buf.write(head.substring(i, i + 2));
  }
  return '₹$buf,$tail';
}

String _month(DateTime d) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];
  return months[d.month - 1];
}

String _aboutText(Tournament tournament) {
  final description = tournament.description.trim();
  if (description.isNotEmpty) return description;
  return '${tournament.name} is a ${tournament.sport.label.toLowerCase()} tournament at ${tournament.location}. ${tournament.format.description}';
}

String _ctaLabel(Tournament tournament) => switch (tournament.status) {
      TournamentStatus.upcoming when tournament.acceptsRegistration =>
        'Register Now',
      TournamentStatus.upcoming => 'Registration Closed',
      TournamentStatus.live => 'Live scores',
      TournamentStatus.completed => 'View results',
      TournamentStatus.draft => 'Not open yet',
    };

bool _ctaEnabled(Tournament tournament) =>
    tournament.acceptsRegistration ||
    tournament.status == TournamentStatus.live ||
    tournament.status == TournamentStatus.completed;

/// Only what the organiser wrote — no toggle / format / scoring auto-lines.
List<String> _ruleLines(Tournament tournament) =>
    organiserRuleLines(tournament.rules);

List<_ScheduleRow> _scheduleRows(Tournament tournament) {
  final planned = tournament.categorySchedule.toList()
    ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  if (planned.isNotEmpty) {
    return [
      for (final entry in planned)
        _ScheduleRow(
          entry.startsAt,
          entry.note.trim().isEmpty ? entry.category.label : entry.note.trim(),
          Fmt.time12(entry.startsAt),
        ),
    ];
  }
  final rows = <_ScheduleRow>[
    _ScheduleRow(
        tournament.start, 'Tournament starts', Fmt.time12(tournament.start)),
  ];
  final sameDay = tournament.start.year == tournament.end.year &&
      tournament.start.month == tournament.end.month &&
      tournament.start.day == tournament.end.day;
  if (!sameDay) {
    rows.add(_ScheduleRow(
        tournament.end, 'Finals & closing', Fmt.time12(tournament.end)));
  }
  return rows;
}
