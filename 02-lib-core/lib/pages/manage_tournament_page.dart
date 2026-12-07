import 'dart:async';

import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/match_card_dedupe.dart';
import '../utils/match_player_search.dart';
import '../utils/open_match.dart';
import '../utils/scoring_sound.dart';
import '../utils/share_link.dart';
import '../utils/tournament_whatsapp_share.dart';
import '../utils/tournament_rules_text.dart';
import '../services/live_backend.dart';
import '../widgets/announcement_dialog.dart';
import '../widgets/host_chat.dart';
import '../widgets/live_ui.dart';
import '../widgets/app_shell.dart';
import '../widgets/common.dart';
import '../widgets/assign_court_dropdown.dart';
import '../widgets/match_scoring_rules_dialog.dart';
import '../widgets/organizer_payments_panel.dart';
import '../widgets/tournament_details_editor.dart';
import '../widgets/tournament_format_panel.dart';
import '../widgets/tournament_rules_box.dart';
import '../widgets/tournament_court_timetable_panel.dart';
import '../widgets/tournament_scoring_editor.dart';
import '../widgets/tournament_umpires_panel.dart';
import '../widgets/player_management_panel.dart';
import '../widgets/tournament_withdrawals_panel.dart';
import '../widgets/tournament_widgets.dart';
import '../widgets/cricket_fixtures_panel.dart';
import '../widgets/cricket_teams_panel.dart';
import '../widgets/cricket_umpire_scoreboard.dart';
import '../widgets/delete_tournament_dialog.dart';
import '../widgets/venue_places_field.dart';

/// Organizer console laid out as a dashboard: an overview plus one screen per
/// job (players, draw, matches, schedule, umpires).
class ManageTournamentPage extends StatefulWidget {
  final String tournamentId;

  const ManageTournamentPage({
    super.key,
    required this.tournamentId,
  });

  @override
  State<ManageTournamentPage> createState() => _ManageTournamentPageState();

  static void _addMatchDialog(
    BuildContext context,
    Tournament tournament,
    List<Registration> regs,
  ) {
    if (tournament.isCricket) {
      _addCricketMatchDialog(context, tournament);
      return;
    }
    final tournamentId = tournament.id;
    final teamA = TextEditingController();
    final teamB = TextEditingController();
    final round = TextEditingController(text: 'Round 1');
    var court = tournament.courtLabels.first;
    final venue = TextEditingController(text: tournament.location);
    final mapsUrl = TextEditingController(text: tournament.mapsUrl ?? '');
    var venueMain = tournament.location.trim();
    var venueDetails = '';
    var venuePlaceId = '';
    var lastPickedDescription = '';
    var category = LeaderboardCategory.mensSingles;
    if (tournament.categories.isNotEmpty) {
      category = tournament.categories.first;
    }
    String? umpireId;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final names = regs
              .where((r) => r.category == category)
              .map((r) => r.displayName)
              .toSet()
              .toList()
            ..sort();
          final umpires = List<TournamentUmpire>.from(tournament.umpires)
            ..sort(
              (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            );
          return AlertDialog(
            title: const Text('Add match'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<LeaderboardCategory>(
                      value: category,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                      ),
                      items: [
                        for (final c in tournament.categories)
                          DropdownMenuItem(value: c, child: Text(c.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => category = v);
                      },
                    ),
                    const SizedBox(height: 8),
                    Text(
                      category.isDoubles
                          ? 'Doubles: enter two player names for each team'
                          : 'Singles: one player per side',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (names.isNotEmpty) ...[
                      DropdownButtonFormField<String>(
                        decoration: InputDecoration(
                          labelText: category.isDoubles
                              ? 'Registered pair — Team A'
                              : 'Player A',
                        ),
                        items: [
                          for (final n in names)
                            DropdownMenuItem(value: n, child: Text(n)),
                        ],
                        onChanged: (v) {
                          if (v != null) teamA.text = v;
                          setLocal(() {});
                        },
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        decoration: InputDecoration(
                          labelText: category.isDoubles
                              ? 'Registered pair — Team B'
                              : 'Player B',
                        ),
                        items: [
                          for (final n in names)
                            DropdownMenuItem(value: n, child: Text(n)),
                        ],
                        onChanged: (v) {
                          if (v != null) teamB.text = v;
                          setLocal(() {});
                        },
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Or type names below',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (category.isDoubles)
                      _DoublesTeamEditors(teamA: teamA, teamB: teamB)
                    else ...[
                      TextField(
                        controller: teamA,
                        decoration: const InputDecoration(
                          labelText: 'Player A',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: teamB,
                        decoration: const InputDecoration(
                          labelText: 'Player B',
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    VenuePlacesField(
                      location: venue,
                      mapsUrl: mapsUrl,
                      fieldLabel: 'Venue / location',
                      isRequired: false,
                      onPlaceSelected: (place) {
                        venueMain = place.mainText.trim().isNotEmpty
                            ? place.mainText.trim()
                            : place.description.trim();
                        venueDetails = place.secondaryText.trim();
                        venuePlaceId = place.placeId;
                        lastPickedDescription = place.description.trim();
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: tournament.courtLabels.contains(court)
                          ? court
                          : tournament.courtLabels.first,
                      decoration: const InputDecoration(
                        labelText: 'Court',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final c in tournament.courtLabels)
                          DropdownMenuItem(value: c, child: Text(c)),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => court = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: round,
                      decoration: const InputDecoration(
                          labelText: 'Round (e.g. Semi final)'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String?>(
                      value: umpireId,
                      decoration: const InputDecoration(
                        labelText: 'Assign umpire',
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Umpire Not Assigned'),
                        ),
                        for (final u in umpires)
                          DropdownMenuItem<String?>(
                            value: u.id,
                            child: Text(u.name),
                          ),
                      ],
                      onChanged: umpires.isEmpty
                          ? null
                          : (v) => setLocal(() => umpireId = v),
                    ),
                    if (umpires.isEmpty)
                      Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Add umpires in Umpires and scoring system to assign one here.',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  String sideA = teamA.text.trim();
                  String sideB = teamB.text.trim();
                  if (category.isDoubles) {
                    final a = LiveMatch.splitSideNames(sideA);
                    final b = LiveMatch.splitSideNames(sideB);
                    if (a.length < 2 || b.length < 2) return;
                    sideA = LiveMatch.joinDoublesSide(a[0], a[1]);
                    sideB = LiveMatch.joinDoublesSide(b[0], b[1]);
                  } else if (sideA.isEmpty || sideB.isEmpty) {
                    return;
                  }
                  String? umpireName;
                  if (umpireId != null) {
                    for (final u in tournament.umpires) {
                      if (u.id == umpireId) {
                        umpireName = u.name;
                        break;
                      }
                    }
                  }
                  final typed = venue.text.trim();
                  final picked =
                      venuePlaceId.isNotEmpty && typed == lastPickedDescription;
                  final id = AppState.instance.addMatch(
                    tournamentId: tournamentId,
                    teamA: sideA,
                    teamB: sideB,
                    round:
                        round.text.trim().isEmpty ? 'Match' : round.text.trim(),
                    court: court,
                    venue: picked && venueMain.isNotEmpty ? venueMain : typed,
                    venueDetails: picked ? venueDetails : '',
                    venueMapsUrl: mapsUrl.text.trim().isEmpty
                        ? null
                        : mapsUrl.text.trim(),
                    venuePlaceId: picked ? venuePlaceId : null,
                    startTime: DateTime.now(),
                    category: category,
                    umpireId: umpireId,
                    umpireName: umpireName,
                  );
                  Navigator.pop(ctx);
                  openMatchScoreboard(context, id);
                },
                child: const Text('Add & open scoreboard'),
              ),
            ],
          );
        },
      ),
    );
  }

  static void _addCricketMatchDialog(
    BuildContext context,
    Tournament tournament,
  ) {
    final teams = AppState.instance.cricketTeamsFor(tournament.id);
    final teamA = TextEditingController();
    final teamB = TextEditingController();
    final round = TextEditingController(text: 'Match');
    final pitches = tournament.pitchLabels;
    var pitch = pitches.first;
    var category = tournament.cricket?.categories.firstOrNull ??
        CricketCategory.open;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final names = teams
              .where((t) => t.category == category)
              .map((t) => t.displayName)
              .toList();
          return AlertDialog(
            title: const Text('Add cricket match'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<CricketCategory>(
                      value: category,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: [
                        for (final c in tournament.cricket?.categories ??
                            CricketCategory.defaults)
                          DropdownMenuItem(value: c, child: Text(c.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => category = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    if (names.isNotEmpty) ...[
                      DropdownButtonFormField<String>(
                        decoration: const InputDecoration(labelText: 'Team A'),
                        items: [
                          for (final n in names)
                            DropdownMenuItem(value: n, child: Text(n)),
                        ],
                        onChanged: (v) {
                          if (v != null) teamA.text = v;
                        },
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        decoration: const InputDecoration(labelText: 'Team B'),
                        items: [
                          for (final n in names)
                            DropdownMenuItem(value: n, child: Text(n)),
                        ],
                        onChanged: (v) {
                          if (v != null) teamB.text = v;
                        },
                      ),
                      const SizedBox(height: 8),
                    ],
                    TextField(
                      controller: teamA,
                      decoration: const InputDecoration(labelText: 'Team A'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: teamB,
                      decoration: const InputDecoration(labelText: 'Team B'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: pitch,
                      decoration: const InputDecoration(labelText: 'Pitch'),
                      items: [
                        for (final p in pitches)
                          DropdownMenuItem(value: p, child: Text(p)),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => pitch = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: round,
                      decoration: const InputDecoration(
                        labelText: 'Round (e.g. Final)',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final a = teamA.text.trim();
                  final b = teamB.text.trim();
                  if (a.isEmpty || b.isEmpty) return;
                  final id = AppState.instance.addMatch(
                    tournamentId: tournament.id,
                    teamA: a,
                    teamB: b,
                    round: round.text.trim().isEmpty
                        ? 'Match'
                        : round.text.trim(),
                    court: pitch,
                    startTime: DateTime.now(),
                  );
                  Navigator.pop(ctx);
                  openMatchScoreboard(context, id);
                },
                child: const Text('Add & open scoreboard'),
              ),
            ],
          );
        },
      ),
    );
  }
}

enum _Section {
  overview('Overview', Icons.dashboard_outlined),
  venue('Venue & dates', Icons.place_outlined),
  entries('Player Management', Icons.people_alt_outlined),
  withdrawals('Withdrawals', Icons.logout_outlined),
  draw('Draws & Fixtures', Icons.account_tree_outlined),
  schedule('Court timetable', Icons.calendar_view_day_outlined),
  umpires('Umpires and scoring system', Icons.sports),
  matches('Matches & Scoring', Icons.scoreboard_outlined),
  messages('Player messages', Icons.chat_bubble_outline),
  rules('Rules', Icons.menu_book_outlined);

  final String label;
  final IconData icon;

  const _Section(this.label, this.icon);

  String labelFor(Tournament t) => switch (this) {
        entries => t.isCricket ? 'Teams' : label,
        draw => t.isCricket ? 'Fixtures' : label,
        schedule => t.isCricket ? 'Pitch timetable' : label,
        umpires => t.isCricket ? 'Umpires' : label,
        _ => label,
      };
}

class _GuidedStep {
  final String title;
  final String subtitle;
  final bool done;
  final _Section? section;

  const _GuidedStep({
    required this.title,
    required this.subtitle,
    required this.done,
    required this.section,
  });
}

class _ManageTournamentPageState extends State<ManageTournamentPage> {
  _Section _section = _Section.overview;
  int _playerTab = 0;
  int _unread = 0;
  String? _inboxUid;
  StreamSubscription<List<HostThreadSummary>>? _inboxSub;

  bool _onDesk(_Section section) =>
      section != _Section.withdrawals &&
      section != _Section.messages &&
      section != _Section.rules &&
      section != _Section.venue;

  void _go(_Section section) {
    setState(() {
      if (section == _Section.withdrawals && !_tournamentIsCricket) {
        _playerTab = 1;
        _section = _Section.entries;
        return;
      }
      if (section != _Section.entries) _playerTab = 0;
      _section = section;
    });
  }

  bool get _tournamentIsCricket =>
      AppState.instance.tournamentById(widget.tournamentId)?.isCricket ?? false;

  @override
  void dispose() {
    _inboxSub?.cancel();
    super.dispose();
  }

  void _ensureInbox(String uid) {
    if (_inboxUid == uid) return;
    _inboxUid = uid;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _inboxUid != uid) return;
      _inboxSub?.cancel();
      _inboxSub = LiveBackend.instance
          .watchOrganizerInbox(
        organizerId: uid,
        tournamentId: widget.tournamentId,
      )
          .listen((threads) {
        final unread = threads.where((thread) => thread.unread).length;
        if (!mounted || unread == _unread) return;
        setState(() => _unread = unread);
      }, onError: (Object error) {
        debugPrint('sports1 inbox: $error');
      });
    });
  }

  _Badge? _badge(_Section section, _ManageData data) {
    if (section == _Section.entries && !data.t.isCricket) {
      final pending = AppState.instance.withdrawals
          .where((w) => w.tournamentId == data.t.id && w.isPending)
          .length;
      if (pending > 0) return _Badge('$pending', AppColors.orange);
    }
    if (section == _Section.withdrawals) {
      final pending = AppState.instance.withdrawals
          .where((w) => w.tournamentId == data.t.id && w.isPending)
          .length;
      if (pending > 0) return _Badge('$pending', AppColors.orange);
    }
    if (section == _Section.messages && _unread > 0) {
      return _Badge('$_unread', AppColors.orange);
    }
    return data.badgeFor(section);
  }

  @override
  Widget build(BuildContext context) {
    final tournamentId = widget.tournamentId;
    return AppScaffold(
      fillViewport: true,
      showFooter: false,
      body: ListenableBuilder(
        listenable: AppState.instance,
        builder: (context, _) {
          final state = AppState.instance;
          final t = state.tournamentById(tournamentId);
          final user = state.currentUser;
          if (user == null) {
            return _blocked(
              EmptyStateBox(
                'Sign in to manage this tournament.',
                action: TextButton(
                  onPressed: () => context.go(
                    '/login?from=${Uri.encodeComponent('/organizer/manage/$tournamentId')}',
                  ),
                  child: const Text('Sign in'),
                ),
              ),
            );
          }
          if (t == null) {
            return _blocked(
              EmptyStateBox(
                'This tournament is not available yet. Open it again from Organizer.',
                action: TextButton(
                  onPressed: () => context.go('/organizer'),
                  child: const Text('← Organizer'),
                ),
              ),
            );
          }
          if (t.organizerId != user.id) {
            return _blocked(
              EmptyStateBox(
                'You are not the organizer of this tournament.',
                action: TextButton(
                  onPressed: () => context.go('/tournament/${t.id}'),
                  child: const Text('View tournament'),
                ),
              ),
            );
          }
          _ensureInbox(user.id);

          final data = _ManageData(state, t, user.id);
          return LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 900;
              final content = wide
                  ? constraints.maxWidth - 248 - 48
                  : constraints.maxWidth - 32;
              final page = ColoredBox(
                color: AppColors.background,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                      wide ? 24 : 16, wide ? 20 : 14, wide ? 24 : 16, 32),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1080),
                        child: _sectionBody(context, data, wide, content),
                      ),
                    ),
                  ],
                ),
              );
              if (!wide) return page;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _sidebar(context, data),
                  Expanded(child: page),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _blocked(Widget child) {
    return SingleChildScrollView(child: PageWidth(child: child));
  }

  Widget _sidebar(BuildContext context, _ManageData d) {
    return Container(
      width: 248,
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(right: BorderSide(color: AppColors.divider)),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 18),
        children: [
          TextButton.icon(
            onPressed: () => AppBackButton.goBack(
              context,
              fallback: '/organizer',
            ),
            style: TextButton.styleFrom(
              alignment: Alignment.centerLeft,
              foregroundColor: AppColors.textSecondary,
            ),
            icon: const Icon(Icons.arrow_back, size: 16),
            label: const Text('Organiser desk'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
            child: Text(
              d.t.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w800,
                fontSize: 15.5,
                height: 1.25,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 2, 10, 14),
            child: Align(
              alignment: Alignment.centerLeft,
              child: StatusBadge(d.t.status),
            ),
          ),
          for (final s in _Section.values)
            if (_onDesk(s)) _navItem(s, d),
        ],
      ),
    );
  }

  Widget _navItem(_Section s, _ManageData d) {
    final selected = _section == s;
    final badge = _badge(s, d);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? AppColors.court : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _go(s),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(s.icon,
                    size: 18,
                    color: selected ? Colors.white : AppColors.inkSoft),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    s.labelFor(d.t),
                    style: TextStyle(
                      color: selected ? Colors.white : AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                if (badge != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: selected
                          ? Colors.white.withValues(alpha: 0.22)
                          : badge.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      badge.text,
                      style: TextStyle(
                        color: selected ? Colors.white : badge.color,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionBody(
    BuildContext context,
    _ManageData d,
    bool wide,
    double content,
  ) {
    if (_section == _Section.overview) {
      return _overview(context, d, content, wide);
    }
    if (_section == _Section.entries && !d.t.isCricket) {
      return PlayerManagementPanel(
        tournament: d.t,
        initialTab: _playerTab,
      );
    }
    final child = switch (_section) {
      _Section.messages => OrganizerInboxPanel(
          tournament: d.t,
          organizerId: d.userId,
        ),
      _Section.entries => d.t.isCricket
          ? CricketTeamsPanel(tournamentId: d.t.id)
          : OrganizerPaymentsPanel(
              tournament: d.t,
              allRegs: d.regs,
            ),
      _Section.withdrawals => TournamentWithdrawalsPanel(tournament: d.t),
      _Section.draw => d.t.isCricket
          ? CricketFixturesPanel(tournamentId: d.t.id)
          : TournamentFormatPanel(tournament: d.t),
      _Section.matches => _OrganizerMatchesBoard(
          tournament: d.t,
          matches: d.matches,
        ),
      _Section.schedule => TournamentCourtTimetablePanel(tournament: d.t),
      _Section.umpires => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TournamentUmpiresPanel(tournament: d.t),
            if (!d.t.isCricket) ...[
              const SizedBox(height: 16),
              TournamentScoringEditor(tournament: d.t),
            ],
          ],
        ),
      _Section.venue => TournamentDetailsEditor(tournament: d.t),
      _Section.rules => TournamentRulesEditor(tournament: d.t),
      _Section.overview => const SizedBox.shrink(),
    };
    final steps = _guidedSteps(d);
    final stepIndex = steps.indexWhere((s) => s.section == _section);
    final bareDraw = (_section == _Section.draw && !d.t.isCricket) ||
        _section == _Section.matches;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!bareDraw) ...[
          _sectionHeader(context, d, wide),
          const SizedBox(height: 14),
        ] else if (!wide) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              tooltip: 'Overview',
              onPressed: () => _go(_Section.overview),
              icon: const Icon(Icons.arrow_back, size: 20),
            ),
          ),
        ],
        if (bareDraw) child else _panel(child: child),
        if (stepIndex >= 0) ...[
          const SizedBox(height: 16),
          _stepNavFooter(context, d, steps, stepIndex),
        ],
      ],
    );
  }

  Widget _sectionHeader(BuildContext context, _ManageData d, bool wide) {
    return Row(
      children: [
        if (!wide) ...[
          Material(
            color: AppColors.surface,
            shape: CircleBorder(
              side: BorderSide(color: AppColors.divider),
            ),
            child: IconButton(
              tooltip: 'Overview',
              onPressed: () => _go(_Section.overview),
              icon: const Icon(Icons.arrow_back, size: 20),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.court.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(_section.icon, color: AppColors.court, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _section.labelFor(d.t),
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                ),
              ),
              Text(
                d.subtitleFor(_section),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _panel({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: child,
    );
  }

  Widget _overview(
    BuildContext context,
    _ManageData d,
    double content,
    bool wide,
  ) {
    final phone = content < 600;
    final columns = content >= 680 ? 4 : 2;
    final compact = (content - 10 * (columns - 1)) / columns < 190;
    final stats = [
      _ManageStat(
        icon: Icons.people_outline,
        color: AppColors.court,
        label: 'Confirmed',
        value: '${d.confirmed}',
        caption: d.pending.isEmpty ? 'Paid and free entries' : 'Open entries',
        compact: compact,
        onTap: () => _go(_Section.entries),
      ),
      _ManageStat(
        icon: Icons.hourglass_bottom,
        color: AppColors.orange,
        label: 'Pending payment',
        value: '${d.pending.length}',
        caption: d.pending.isEmpty ? 'Nothing pending' : 'Awaiting payment',
        compact: compact,
        onTap: () => _go(_Section.entries),
      ),
      _ManageStat(
        icon: Icons.scoreboard_outlined,
        color: AppColors.blue,
        label: 'Matches',
        value: '${d.matches.length}',
        caption: '${d.finished} finished',
        compact: compact,
        onTap: () => _go(_Section.matches),
      ),
      _ManageStat(
        icon: Icons.sensors,
        color: AppColors.live,
        label: 'Live now',
        value: '${d.live}',
        caption: d.live == 1 ? 'Match on court' : 'Matches on court',
        compact: compact,
        onTap: () => _go(_Section.matches),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _hero(context, d, phone),
        const SizedBox(height: 14),
        _grid(stats, columns),
        const SizedBox(height: 18),
        if (content >= 760)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: _checklist(context, d)),
              const SizedBox(width: 14),
              Expanded(flex: 2, child: _quickActions(context, d)),
            ],
          )
        else ...[
          _checklist(context, d),
          const SizedBox(height: 14),
          _quickActions(context, d),
        ],
        if (!wide) ...[
          const SizedBox(height: 18),
          Text(
            'Manage',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 17,
            ),
          ),
          const SizedBox(height: 10),
          _grid(
            [
              for (final s in _Section.values.skip(1))
                if (_onDesk(s))
                  _SectionTile(
                    section: s,
                    title: s.labelFor(d.t),
                    subtitle: s == _Section.messages && _unread > 0
                        ? '$_unread waiting for a reply'
                        : d.subtitleFor(s),
                    badge: _badge(s, d),
                    onTap: () => _go(s),
                  ),
            ],
            columns,
          ),
        ],
      ],
    );
  }

  Widget _hero(BuildContext context, _ManageData d, bool phone) {
    final t = d.t;
    final state = AppState.instance;
    Widget? primary;
    if (t.status == TournamentStatus.draft) {
      primary = _heroButton(
        icon: Icons.publish_outlined,
        label: 'Publish tournament',
        onTap: () {
          state.publishTournament(t.id);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Tournament published'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
      );
    } else if (t.status == TournamentStatus.upcoming) {
      primary = _heroButton(
        icon: Icons.play_arrow,
        label: 'Go LIVE',
        color: AppColors.live,
        onTap: () => state.setTournamentStatus(t.id, TournamentStatus.live),
      );
    } else if (t.status == TournamentStatus.live) {
      primary = _heroButton(
        icon: Icons.flag,
        label: 'Complete tournament',
        color: AppColors.ink,
        onTap: () =>
            state.setTournamentStatus(t.id, TournamentStatus.completed),
      );
    }
    final editChanges = t.status != TournamentStatus.completed
        ? _heroButton(
            icon: Icons.edit_outlined,
            label: 'Edit changes',
            color: Colors.white,
            foreground: AppColors.ink,
            onTap: () => context.go('/organizer/edit/${t.id}'),
          )
        : null;
    final share = t.status == TournamentStatus.draft
        ? null
        : _whatsAppShare(t);
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        padding: EdgeInsets.fromLTRB(
            phone ? 18 : 24, phone ? 18 : 22, phone ? 18 : 24, phone ? 18 : 22),
        decoration: const BoxDecoration(
          color: Colors.black,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (t.status == TournamentStatus.live)
                  const LiveBadge(label: 'LIVE NOW', fontSize: 11.5)
                else
                  _HeroChip(text: _statusLabel(t.status)),
                const SizedBox(width: 8),
                Flexible(child: _HeroChip(text: t.format.label)),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              t.name,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: phone ? 22 : 28,
                letterSpacing: -0.4,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                _heroFact(Icons.event, Fmt.range(t.start, t.end)),
                if (t.location.trim().isNotEmpty)
                  _heroFact(Icons.place_outlined, t.location.trim()),
                _heroFact(Icons.grid_view,
                    '${t.courtCount} court${t.courtCount == 1 ? '' : 's'}'),
              ],
            ),
            if (primary != null || editChanges != null || share != null) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  if (primary != null)
                    phone
                        ? SizedBox(width: double.infinity, child: primary)
                        : primary,
                  if (editChanges != null)
                    phone
                        ? SizedBox(width: double.infinity, child: editChanges)
                        : editChanges,
                  if (share != null)
                    phone
                        ? SizedBox(width: double.infinity, child: share)
                        : share,
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _statusLabel(TournamentStatus s) => switch (s) {
        TournamentStatus.draft => 'DRAFT',
        TournamentStatus.upcoming => 'UPCOMING',
        TournamentStatus.live => 'LIVE',
        TournamentStatus.completed => 'COMPLETED',
      };

  Widget _heroFact(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: Colors.white, size: 15),
        const SizedBox(width: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
        ),
      ],
    );
  }

  Widget _whatsAppShare(Tournament tournament) {
    return FilledButton.icon(
      onPressed: () => shareCompletedTournament(tournament),
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFF25D366),
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
      ),
      icon: const FaIcon(FontAwesomeIcons.whatsapp, size: 18),
      label: const Text('Share on WhatsApp'),
    );
  }

  Widget _heroButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
    Color? foreground,
  }) {
    final bg = color ?? Colors.white;
    final fg = foreground ??
        (color != null ? Colors.white : AppColors.courtDark);
    return FilledButton.icon(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }

  List<_GuidedStep> _guidedSteps(_ManageData d) {
    final t = d.t;
    return [
      _GuidedStep(
        title: 'Publish the tournament',
        subtitle: 'Players can find it and register',
        done: t.status != TournamentStatus.draft,
        section: null,
      ),
      _GuidedStep(
        title: 'Build the court timetable',
        subtitle: d.subtitleFor(_Section.schedule),
        done: d.matches.any((m) =>
            m.court.trim().isNotEmpty &&
            m.status != LiveMatchStatus.finished),
        section: _Section.schedule,
      ),
      _GuidedStep(
        title: 'Add umpires',
        subtitle: d.subtitleFor(_Section.umpires),
        done: t.umpires.isNotEmpty,
        section: _Section.umpires,
      ),
      _GuidedStep(
        title: 'Generate the draw',
        subtitle:
            d.matches.isEmpty ? 'No fixtures yet' : _matchCount(d.matches.length),
        done: d.matches.isNotEmpty,
        section: _Section.draw,
      ),
      _GuidedStep(
        title: 'Go live and score',
        subtitle: d.live > 0 ? '${d.live} live now' : 'Start matches from Matches',
        done: t.status == TournamentStatus.live ||
            t.status == TournamentStatus.completed,
        section: _Section.matches,
      ),
    ];
  }

  Widget _checklist(BuildContext context, _ManageData d) {
    final steps = _guidedSteps(d);
    final done = steps.where((s) => s.done).length;
    final nextIndex = steps.indexWhere((s) => !s.done);
    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Next steps',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              Text(
                '$done of ${steps.length} done',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: done / steps.length,
              minHeight: 6,
              backgroundColor: AppColors.surfaceMuted,
              color: AppColors.court,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < steps.length; i++)
            Builder(
              builder: (context) {
                final s = steps[i];
                final isFocus = nextIndex == i;
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: s.section == null ? null : () => _go(s.section!),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(
                      children: [
                        Icon(
                          s.done
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: s.done || isFocus
                              ? AppColors.court
                              : AppColors.divider,
                          size: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '${i + 1}/${steps.length}  ${s.title}',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: isFocus || s.done
                                  ? FontWeight.w800
                                  : FontWeight.w700,
                            ),
                          ),
                        ),
                        if (s.done)
                          Icon(Icons.check,
                              color: AppColors.court, size: 18)
                        else if (s.section != null)
                          Icon(Icons.chevron_right,
                              color: AppColors.textSecondary, size: 20),
                      ],
                    ),
                  ),
                );
              },
            ),
          if (done == steps.length)
            Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'All 5 steps are done.',
                style: TextStyle(
                  color: AppColors.courtDark,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            )
          else if (nextIndex >= 0) ...[
            const SizedBox(height: 12),
            _stepNextButton(context, d, steps, nextIndex),
          ],
        ],
      ),
    );
  }

  Widget _stepNextButton(
    BuildContext context,
    _ManageData d,
    List<_GuidedStep> steps,
    int index,
  ) {
    final step = steps[index];
    final isPublish = step.section == null;
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: () {
          if (isPublish) {
            AppState.instance.publishTournament(d.t.id);
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Tournament published — players can find it',
                ),
                behavior: SnackBarBehavior.floating,
              ),
            );
            return;
          }
          _go(step.section!);
        },
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.court,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
        ),
        icon: Icon(
          isPublish ? Icons.publish_outlined : Icons.arrow_forward_rounded,
          size: 18,
        ),
        label: Text(
          isPublish
              ? 'Publish tournament'
              : 'Next · ${index + 1}/${steps.length} ${step.title}',
        ),
      ),
    );
  }

  Widget _stepNavFooter(
    BuildContext context,
    _ManageData d,
    List<_GuidedStep> steps,
    int stepIndex,
  ) {
    final current = steps[stepIndex];
    final nextIndex = stepIndex + 1;
    final hasNext = nextIndex < steps.length;
    final next = hasNext ? steps[nextIndex] : null;
    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${stepIndex + 1}/${steps.length}  ${current.title}',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            current.done
                ? 'Done — continue when you are ready'
                : current.subtitle,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 12),
          if (hasNext && next != null && next.section != null)
            _stepNextButton(context, d, steps, nextIndex)
          else
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _go(_Section.overview),
                icon: const Icon(Icons.dashboard_outlined, size: 18),
                label: const Text('Back to overview'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.court,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  textStyle: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _quickActions(BuildContext context, _ManageData d) {
    final t = d.t;
    final actions = <_QuickAction>[
      if (t.status != TournamentStatus.completed)
        _QuickAction(
          Icons.edit_outlined,
          'Edit changes',
          () => context.go('/organizer/edit/${t.id}'),
        ),
      _QuickAction(
        Icons.add_circle_outline,
        'Add match',
        () => ManageTournamentPage._addMatchDialog(context, t, d.confirmedRegs),
      ),
      _QuickAction(
        Icons.tv,
        'Big screen',
        () => context.go('/organizer/spectator/${t.id}'),
      ),
      if (t.status != TournamentStatus.draft)
        _QuickAction(
          Icons.chat,
          'Share on WhatsApp',
          () => shareCompletedTournament(t),
        ),
      _QuickAction(Icons.link, 'Share link', () async {
        final url = ShareLink.tournament(t.id);
        await Clipboard.setData(ClipboardData(text: url));
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tournament link copied'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }),
      if (!t.isFriendly && t.status != TournamentStatus.draft)
        _QuickAction(
          Icons.campaign_outlined,
          'Message all',
          () => showAnnouncementDialog(
            context,
            tournament: t,
            authorId: d.userId,
            recipientCount: d.confirmedRegs.length,
          ),
        ),
      _QuickAction(
        Icons.open_in_new,
        'Public page',
        () => context.go('/tournament/${t.id}'),
      ),
      _QuickAction(
        Icons.delete_outline,
        'Delete tournament',
        () => confirmAndDeleteTournament(
          context,
          t,
          leaveManagePage: true,
        ),
      ),
    ];
    return _panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quick actions',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 10),
          _grid(
            [for (final a in actions) _QuickActionTile(action: a)],
            2,
            gap: 8,
          ),
        ],
      ),
    );
  }

  Widget _grid(List<Widget> children, int columns, {double gap = 10}) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      if (i > 0) rows.add(SizedBox(height: gap));
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var j = 0; j < columns; j++) ...[
              if (j > 0) SizedBox(width: gap),
              Expanded(
                child: i + j < children.length
                    ? children[i + j]
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

String _matchCount(int n) => n == 1 ? '1 match' : '$n matches';

class _Badge {
  final String text;
  final Color color;

  const _Badge(this.text, this.color);
}

/// Numbers the dashboard reads more than once per build.
class _ManageData {
  final Tournament t;
  final String userId;
  final List<Registration> regs;
  final List<Registration> confirmedRegs;
  final List<Registration> pending;
  final int confirmed;
  final List<LiveMatch> matches;
  final int live;
  final int finished;

  factory _ManageData(AppState state, Tournament t, String userId) {
    final regs = state.registrationsFor(t.id);
    final matches = state.matchesFor(t.id);
    return _ManageData._(
      t: t,
      userId: userId,
      regs: regs,
      confirmedRegs: regs.where((r) => r.isConfirmed).toList(),
      pending: state.pendingRegistrationsFor(t.id),
      confirmed: state.confirmedRegistrationsFor(t.id),
      matches: matches,
      live: matches.where((m) => m.status == LiveMatchStatus.live).length,
      finished:
          matches.where((m) => m.status == LiveMatchStatus.finished).length,
    );
  }

  const _ManageData._({
    required this.t,
    required this.userId,
    required this.regs,
    required this.confirmedRegs,
    required this.pending,
    required this.confirmed,
    required this.matches,
    required this.live,
    required this.finished,
  });

  String subtitleFor(_Section s) => switch (s) {
        _Section.overview => 'Everything about this tournament at a glance',
        _Section.messages =>
          'Players message you here. Reply when you are available',
        _Section.entries => t.isCricket
            ? (pending.isEmpty
                ? '$confirmed confirmed'
                : '${pending.length} pending · $confirmed confirmed')
            : 'Registrations, payments, withdrawals and attendance',
        _Section.withdrawals => () {
            final all = AppState.instance.withdrawals
                .where((w) => w.tournamentId == t.id)
                .length;
            final pendingW = AppState.instance.withdrawals
                .where((w) => w.tournamentId == t.id && w.isPending)
                .length;
            if (all == 0) return 'No withdrawals yet';
            if (pendingW == 0) return '$all decided';
            return '$pendingW awaiting Accept / Reject';
          }(),
        _Section.draw => t.format.label,
        _Section.matches => matches.isEmpty
            ? 'No matches yet'
            : live > 0
                ? '${_matchCount(matches.length)} · $live live'
                : _matchCount(matches.length),
        _Section.schedule => matches.isEmpty
            ? 'Generate the draw, then place matches on courts'
            : '${matches.where((m) => m.court.trim().isNotEmpty).length} '
                'matches on courts',
        _Section.umpires => t.umpires.isEmpty
            ? (t.isCricket ? 'None added' : 'Roster and scoring system')
            : '${t.umpires.length} on the roster',
        _Section.venue => t.location.trim().isEmpty
            ? 'Where and when the event runs'
            : t.location.trim(),
        _Section.rules => organiserRulesText(t.rules).isEmpty
            ? 'Not written yet'
            : 'Shown to players on the tournament page',
      };

      _Badge? badgeFor(_Section s) => switch (s) {
        _Section.entries when pending.isNotEmpty =>
          _Badge('${pending.length}', AppColors.orange),
        _Section.entries => _Badge('$confirmed', AppColors.court),
        _Section.withdrawals => () {
            final pendingW = AppState.instance.withdrawals
                .where((w) => w.tournamentId == t.id && w.isPending)
                .length;
            return pendingW > 0 ? _Badge('$pendingW', AppColors.orange) : null;
          }(),
        _Section.matches when live > 0 => _Badge('$live live', AppColors.live),
        _Section.matches when matches.isNotEmpty =>
          _Badge('${matches.length}', AppColors.blue),
        _ => null,
      };
}

class _HeroChip extends StatelessWidget {
  final String text;

  const _HeroChip({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 11.5,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _ManageStat extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String caption;
  final double? progress;
  final bool compact;
  final VoidCallback onTap;

  const _ManageStat({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.caption,
    required this.compact,
    required this.onTap,
    this.progress,
  });

  @override
  Widget build(BuildContext context) {
    final badge = Container(
      width: compact ? 32 : 36,
      height: compact ? 32 : 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: color, size: compact ? 16 : 18),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 22,
            ),
          ),
        ),
        if (progress != null) ...[
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              backgroundColor: AppColors.surfaceMuted,
              color: color,
            ),
          ),
          const SizedBox(height: 3),
        ],
        Text(
          caption,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 11,
          ),
        ),
      ],
    );
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.all(compact ? 12 : 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.divider),
          ),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [badge, const SizedBox(height: 8), text],
                )
              : Row(
                  children: [
                    badge,
                    const SizedBox(width: 10),
                    Expanded(child: text),
                  ],
                ),
        ),
      ),
    );
  }
}

class _QuickAction {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickAction(this.icon, this.label, this.onTap);
}

class _QuickActionTile extends StatelessWidget {
  final _QuickAction action;

  const _QuickActionTile({required this.action});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceMuted,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: action.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Icon(action.icon, color: AppColors.court, size: 19),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  action.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTile extends StatelessWidget {
  final _Section section;
  final String title;
  final String subtitle;
  final _Badge? badge;
  final VoidCallback onTap;

  const _SectionTile({
    required this.section,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.divider),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.court.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(section.icon, color: AppColors.court, size: 18),
                  ),
                  const Spacer(),
                  if (badge != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: badge!.color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        badge!.text,
                        style: TextStyle(
                          color: badge!.color,
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DoublesTeamEditors extends StatefulWidget {
  final TextEditingController teamA;
  final TextEditingController teamB;

  const _DoublesTeamEditors({required this.teamA, required this.teamB});

  @override
  State<_DoublesTeamEditors> createState() => _DoublesTeamEditorsState();
}

class _DoublesTeamEditorsState extends State<_DoublesTeamEditors> {
  late final TextEditingController _a1;
  late final TextEditingController _a2;
  late final TextEditingController _b1;
  late final TextEditingController _b2;
  bool _writing = false;

  @override
  void initState() {
    super.initState();
    final a = LiveMatch.splitSideNames(widget.teamA.text);
    final b = LiveMatch.splitSideNames(widget.teamB.text);
    _a1 = TextEditingController(
      text: a.isNotEmpty ? a.first : widget.teamA.text,
    );
    _a2 = TextEditingController(text: a.length >= 2 ? a[1] : '');
    _b1 = TextEditingController(
      text: b.isNotEmpty ? b.first : widget.teamB.text,
    );
    _b2 = TextEditingController(text: b.length >= 2 ? b[1] : '');
    _a1.addListener(_pushA);
    _a2.addListener(_pushA);
    _b1.addListener(_pushB);
    _b2.addListener(_pushB);
    widget.teamA.addListener(_pullA);
    widget.teamB.addListener(_pullB);
  }

  @override
  void dispose() {
    widget.teamA.removeListener(_pullA);
    widget.teamB.removeListener(_pullB);
    _a1.dispose();
    _a2.dispose();
    _b1.dispose();
    _b2.dispose();
    super.dispose();
  }

  void _pullA() {
    if (_writing) return;
    final parts = LiveMatch.splitSideNames(widget.teamA.text);
    _a1.text = parts.isNotEmpty ? parts.first : widget.teamA.text;
    _a2.text = parts.length >= 2 ? parts[1] : '';
  }

  void _pullB() {
    if (_writing) return;
    final parts = LiveMatch.splitSideNames(widget.teamB.text);
    _b1.text = parts.isNotEmpty ? parts.first : widget.teamB.text;
    _b2.text = parts.length >= 2 ? parts[1] : '';
  }

  void _pushA() {
    _writing = true;
    widget.teamA.text = LiveMatch.joinDoublesSide(_a1.text, _a2.text);
    _writing = false;
  }

  void _pushB() {
    _writing = true;
    widget.teamB.text = LiveMatch.joinDoublesSide(_b1.text, _b2.text);
    _writing = false;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'TEAM A',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _a1,
          decoration: const InputDecoration(labelText: 'Player 1'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _a2,
          decoration: const InputDecoration(labelText: 'Player 2'),
        ),
        const SizedBox(height: 14),
        const Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'TEAM B',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _b1,
          decoration: const InputDecoration(labelText: 'Player 1'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _b2,
          decoration: const InputDecoration(labelText: 'Player 2'),
        ),
      ],
    );
  }
}

/// One match with organizer scoring controls.
class _MatchConsole extends StatelessWidget {
  final LiveMatch match;
  final Tournament tournament;
  final Sport sport;
  final String tournamentName;

  const _MatchConsole({
    super.key,
    required this.match,
    required this.tournament,
    required this.sport,
    required this.tournamentName,
  });

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final m = match;

    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LiveScoreTile(
            match: m,
            sport: sport,
            tournamentName: tournamentName,
            onTap: () => openMatchScoreboard(context, m.id),
          ),
          const SizedBox(height: 12),
          AssignCourtDropdown(tournament: tournament, match: m),
          const SizedBox(height: 8),
          AssignUmpireDropdown(tournament: tournament, match: m),
          const SizedBox(height: 14),
          if (m.status == LiveMatchStatus.upcoming)
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (m.canStartPlay)
                  ElevatedButton.icon(
                    onPressed: () async {
                      final cricket =
                          tournament.isCricket || m.isCricketMatch;
                      if (cricket) {
                        final started = await showCricketMatchStartDialog(
                          context,
                          match: m,
                        );
                        if (started != true || !context.mounted) return;
                        openMatchScoreboard(context, m.id);
                        return;
                      }
                      final rules = await showMatchScoringStartDialog(
                        context,
                        match: m,
                      );
                      if (rules == null || !context.mounted) return;
                      state.startMatch(
                        m.id,
                        bestOf: rules.bestOf,
                        pointsToWin: rules.pointsToWin,
                        deuceEnabled: rules.deuceEnabled,
                        deuceCap: rules.deuceCap,
                        deuceDecidingPoint: rules.deuceCap,
                        servingPlayerA: rules.servingPlayerA,
                        receivingPlayerB: rules.receivingPlayerB,
                        serverSideA: rules.serverSideA,
                      );
                      openMatchScoreboard(context, m.id);
                    },
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.red),
                    icon: const Icon(Icons.play_arrow, size: 18),
                    label: const Text('Start & open scoreboard'),
                  )
                else
                  Text(
                    tournament.isCricket
                        ? 'Waiting for both teams — start unlocks when the '
                            'fixture is decided.'
                        : 'Waiting for both players — start unlocks when the '
                            'fixture is decided.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: () => openMatchScoreboard(context, m.id),
                  icon: const Icon(Icons.tv, size: 18),
                  label: const Text('Preview board'),
                ),
              ],
            )
          else if (m.status == LiveMatchStatus.live &&
              (tournament.isCricket || m.isCricketMatch)) ...[
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                ElevatedButton.icon(
                  onPressed: () => openMatchScoreboard(context, m.id),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.court,
                  ),
                  icon: const Icon(Icons.sports_cricket, size: 18),
                  label: const Text('Open scoreboard'),
                ),
                OutlinedButton.icon(
                  onPressed: () => state.undoCricketBall(m.id),
                  icon: const Icon(Icons.undo, size: 18),
                  label: const Text('Undo ball'),
                ),
                OutlinedButton.icon(
                  onPressed: () => state.endCricketInnings(m.id),
                  icon: const Icon(Icons.flag_outlined, size: 18),
                  label: const Text('End innings'),
                ),
                ElevatedButton.icon(
                  onPressed: () => state.finishCricketMatch(m.id),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.buttonBg,
                    foregroundColor: AppColors.buttonFg,
                  ),
                  icon: const Icon(Icons.flag, size: 18),
                  label: const Text('Finish match'),
                ),
              ],
            ),
          ] else if (m.status == LiveMatchStatus.live) ...[
            if (m.currentGameComplete)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  m.wouldWinMatchOnClose
                      ? 'Set complete — match is won. Open the scoreboard or tap Finish set.'
                      : 'Set complete — open the scoreboard for Next Set, or tap below.',
                  style: TextStyle(
                    color: AppColors.court,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                ElevatedButton.icon(
                  onPressed: () => openMatchScoreboard(context, m.id),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.court),
                  icon: const Icon(Icons.sports_tennis, size: 18),
                  label: const Text('Open scoreboard'),
                ),
                _ScoreButtons(
                  label: m.teamA,
                  onAdd: m.currentGameComplete
                      ? null
                      : () {
                          ScoringSound.unlock();
                          state.addPoint(m.id, toA: true);
                        },
                  onRemove: m.currentGameComplete
                      ? null
                      : () => state.addPoint(m.id, toA: true, amount: -1),
                ),
                _ScoreButtons(
                  label: m.teamB,
                  onAdd: m.currentGameComplete
                      ? null
                      : () {
                          ScoringSound.unlock();
                          state.addPoint(m.id, toA: false);
                        },
                  onRemove: m.currentGameComplete
                      ? null
                      : () => state.addPoint(m.id, toA: false, amount: -1),
                ),
                OutlinedButton.icon(
                  onPressed: state.canUndoPoint(m.id)
                      ? () => state.undoPoint(m.id)
                      : null,
                  icon: const Icon(Icons.undo, size: 18),
                  label: const Text('Undo'),
                ),
                OutlinedButton.icon(
                  onPressed: () => state.closePeriod(m.id),
                  icon: const Icon(Icons.skip_next, size: 18),
                  label: Text(
                    m.wouldWinMatchOnClose
                        ? 'Finish match'
                        : (m.currentGameComplete ? 'Next set' : 'End game'),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed:
                      m.matchWonByGames ? () => state.finishMatch(m.id) : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.buttonBg,
                    foregroundColor: AppColors.buttonFg,
                  ),
                  icon: const Icon(Icons.flag, size: 18),
                  label: Text(
                    m.matchWonByGames
                        ? 'Finish match'
                        : 'Best of ${m.bestOf} · first to ${m.gamesToWin}',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final url = ShareLink.match(m.id);
                    await Clipboard.setData(ClipboardData(text: url));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Match link copied'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  icon: const Icon(Icons.ios_share, size: 18),
                  label: const Text('Share'),
                ),
              ],
            ),
          ] else
            Row(
              children: [
                Text(
                  'Match finished — result is published.',
                  style:
                      TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => openMatchScoreboard(context, m.id),
                  child: const Text('View board ›'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ScoreButtons extends StatelessWidget {
  final String label;
  final VoidCallback? onAdd;
  final VoidCallback? onRemove;

  const _ScoreButtons({
    required this.label,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.navy,
                fontSize: 13.5,
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            onPressed: onRemove,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove_circle_outline,
                color: AppColors.red, size: 22),
            tooltip: '-1',
          ),
          IconButton(
            onPressed: onAdd,
            visualDensity: VisualDensity.compact,
            icon:
                Icon(Icons.add_circle, color: AppColors.green, size: 26),
            tooltip: '+1',
          ),
        ],
      ),
    );
  }
}

/// Matches grouped by court so the organizer can see who is playing where.
class _OrganizerMatchesBoard extends StatefulWidget {
  final Tournament tournament;
  final List<LiveMatch> matches;

  const _OrganizerMatchesBoard({
    required this.tournament,
    required this.matches,
  });

  @override
  State<_OrganizerMatchesBoard> createState() => _OrganizerMatchesBoardState();
}

enum _ScoreFilter { all, live, upcoming, finished }

class _OrganizerMatchesBoardState extends State<_OrganizerMatchesBoard> {
  static const _done = Color(0xFF17803D);

  LeaderboardCategory? _category;
  _ScoreFilter _status = _ScoreFilter.all;
  String? _stage;
  String? _court;
  final _search = TextEditingController();
  String _query = '';
  bool _liveOpen = true;
  bool _upcomingOpen = true;
  bool _doneOpen = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matchesQuery(LiveMatch m) {
    if (matchFeaturesPlayer(m, _query)) return true;
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (m.round.toLowerCase().contains(q)) return true;
    if (m.court.toLowerCase().contains(q)) return true;
    if (m.category.shortLabel.toLowerCase().contains(q)) return true;
    if (m.category.label.toLowerCase().contains(q)) return true;
    return false;
  }

  void _open(BuildContext context, LiveMatch m) {
    if (m.status == LiveMatchStatus.upcoming) {
      showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(8),
              child: _MatchConsole(
                match: m,
                tournament: widget.tournament,
                sport: widget.tournament.sport,
                tournamentName: widget.tournament.name,
              ),
            ),
          ),
        ),
      );
      return;
    }
    openMatchScoreboard(context, m.id);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tournament;
    final visible = dedupeMatchCards(widget.matches)
        .where((m) => m.teamA != 'BYE' && m.teamB != 'BYE')
        .toList();
    final categories = t.categories;
    final category =
        _category != null && categories.contains(_category) ? _category : null;
    final stages = visible
        .map((m) => m.round.trim())
        .where((r) => r.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final stage = _stage != null && stages.contains(_stage) ? _stage : null;
    final courts = t.courtLabels;
    final hasUnassigned = visible.any((m) => m.court.trim().isEmpty);
    final court = _court == '__none__'
        ? (hasUnassigned ? '__none__' : null)
        : (_court != null && courts.contains(_court) ? _court : null);

    final scoped = visible.where((m) {
      if (category != null && m.category != category) return false;
      if (!_matchesQuery(m)) return false;
      if (stage != null && m.round.trim() != stage) return false;
      if (court == '__none__' && m.court.trim().isNotEmpty) return false;
      if (court != null && court != '__none__' && m.court.trim() != court) {
        return false;
      }
      return true;
    }).toList();

    final live = scoped.where((m) => m.status == LiveMatchStatus.live).toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final upcoming =
        scoped.where((m) => m.status == LiveMatchStatus.upcoming).toList()
          ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final finished =
        scoped.where((m) => m.status == LiveMatchStatus.finished).toList()
          ..sort((a, b) => b.startTime.compareTo(a.startTime));
    final shown = switch (_status) {
      _ScoreFilter.all => scoped.length,
      _ScoreFilter.live => live.length,
      _ScoreFilter.upcoming => upcoming.length,
      _ScoreFilter.finished => finished.length,
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(context, t),
          const SizedBox(height: 16),
          _categoryRow(categories, category),
          const SizedBox(height: 12),
          _toolbar(
            live: live.length,
            upcoming: upcoming.length,
            finished: finished.length,
            all: scoped.length,
            stages: stages,
            stage: stage,
            courts: courts,
            court: court,
            hasUnassigned: hasUnassigned,
          ),
          const SizedBox(height: 16),
          if (visible.isEmpty)
            const EmptyStateBox(
              'No matches yet. Generate the draw, or add a match.',
            )
          else if (shown == 0)
            EmptyStateBox(
              _query.trim().isEmpty
                  ? 'No matches for these filters.'
                  : 'No match found for "${_query.trim()}".',
            )
          else ...[
            if (_status == _ScoreFilter.all || _status == _ScoreFilter.live)
              _group(
                title: 'LIVE NOW',
                count: live.length,
                open: _liveOpen,
                onToggle: () => setState(() => _liveOpen = !_liveOpen),
                icon: const Icon(Icons.circle, size: 10, color: AppColors.live),
                color: AppColors.live,
                matches: live,
              ),
            if (_status == _ScoreFilter.all || _status == _ScoreFilter.upcoming)
              _group(
                title: 'UPCOMING',
                count: upcoming.length,
                open: _upcomingOpen,
                onToggle: () => setState(() => _upcomingOpen = !_upcomingOpen),
                icon: const Icon(
                  Icons.schedule,
                  size: 16,
                  color: AppColors.court,
                ),
                color: AppColors.court,
                matches: upcoming,
              ),
            if (_status == _ScoreFilter.all || _status == _ScoreFilter.finished)
              _group(
                title: 'COMPLETED',
                count: finished.length,
                open: _doneOpen,
                onToggle: () => setState(() => _doneOpen = !_doneOpen),
                icon: const Icon(Icons.check_circle, size: 16, color: _done),
                color: _done,
                tint: const Color(0xFFE8F6EE),
                matches: finished,
              ),
          ],
        ],
      ),
    );
  }

  Widget _header(BuildContext context, Tournament t) {
    final add = FilledButton.icon(
      onPressed: () => ManageTournamentPage._addMatchDialog(
        context,
        t,
        AppState.instance
            .registrationsFor(t.id)
            .where((r) => r.isConfirmed)
            .toList(),
      ),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.court,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
      icon: const Icon(Icons.add, size: 18),
      label: const Text('Add Match'),
    );
    final title = Row(
      children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.court.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.scoreboard_outlined,
            color: AppColors.court,
            size: 22,
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Matches & Scoring',
                style: TextStyle(
                  color: AppColors.court,
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                  height: 1.15,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Track live matches, update scores and manage match results.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 640) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              title,
              const SizedBox(height: 12),
              Align(alignment: Alignment.centerRight, child: add),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: title),
            const SizedBox(width: 12),
            add,
          ],
        );
      },
    );
  }

  Widget _categoryRow(
    List<LeaderboardCategory> categories,
    LeaderboardCategory? category,
  ) {
    return Row(
      children: [
        const Text(
          'Categories',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 13.5,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _pill(
                  label: 'All Categories',
                  selected: category == null,
                  onTap: () => setState(() => _category = null),
                ),
                for (final c in categories) ...[
                  const SizedBox(width: 8),
                  _pill(
                    label: '${c.shortLabel}  ${c.kind.label}',
                    selected: category == c,
                    onTap: () => setState(() => _category = c),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _toolbar({
    required int all,
    required int live,
    required int upcoming,
    required int finished,
    required List<String> stages,
    required String? stage,
    required List<String> courts,
    required String? court,
    required bool hasUnassigned,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final filters = Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _statusChip(
              icon: Icons.grid_view_rounded,
              label: 'All ($all)',
              selected: _status == _ScoreFilter.all,
              color: AppColors.court,
              onTap: () => setState(() => _status = _ScoreFilter.all),
            ),
            _statusChip(
              icon: Icons.circle,
              iconSize: 10,
              label: 'Live ($live)',
              selected: _status == _ScoreFilter.live,
              color: AppColors.live,
              onTap: () => setState(() => _status = _ScoreFilter.live),
            ),
            _statusChip(
              icon: Icons.schedule,
              label: 'Upcoming ($upcoming)',
              selected: _status == _ScoreFilter.upcoming,
              color: AppColors.court,
              onTap: () => setState(() => _status = _ScoreFilter.upcoming),
            ),
            _statusChip(
              icon: Icons.check_circle_outline,
              label: 'Completed ($finished)',
              selected: _status == _ScoreFilter.finished,
              color: _done,
              onTap: () => setState(() => _status = _ScoreFilter.finished),
            ),
          ],
        );
        final search = SizedBox(
          width: constraints.maxWidth < 860 ? double.infinity : 240,
          child: TextField(
            controller: _search,
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: 'Search match, player or team...',
              prefixIcon: const Icon(Icons.search, size: 20),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.divider),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.divider),
              ),
            ),
          ),
        );
        final menus = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _menu<String?>(
              value: stage,
              width: 132,
              items: [
                const DropdownMenuItem(value: null, child: Text('All Stages')),
                for (final s in stages)
                  DropdownMenuItem(
                    value: s,
                    child: Text(s, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _stage = v),
            ),
            const SizedBox(width: 8),
            _menu<String?>(
              value: court,
              width: 128,
              items: [
                const DropdownMenuItem(value: null, child: Text('All Courts')),
                for (final c in courts)
                  DropdownMenuItem(value: c, child: Text(c)),
                if (hasUnassigned)
                  const DropdownMenuItem(
                    value: '__none__',
                    child: Text('Unassigned'),
                  ),
              ],
              onChanged: (v) => setState(() => _court = v),
            ),
          ],
        );
        if (constraints.maxWidth < 860) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              filters,
              const SizedBox(height: 10),
              search,
              const SizedBox(height: 8),
              menus,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: filters),
            const SizedBox(width: 10),
            search,
            const SizedBox(width: 8),
            menus,
          ],
        );
      },
    );
  }

  Widget _group({
    required String title,
    required int count,
    required bool open,
    required VoidCallback onToggle,
    required Widget icon,
    required Color color,
    Color? tint,
    required List<LiveMatch> matches,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: tint ?? Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  children: [
                    icon,
                    const SizedBox(width: 8),
                    Text(
                      '$title  ·  $count match${count == 1 ? '' : 'es'}',
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        letterSpacing: 0.3,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      open ? Icons.expand_less : Icons.expand_more,
                      color: color,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (open) ...[
            const SizedBox(height: 8),
            if (matches.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: Text(
                  'None right now.',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 980
                      ? 3
                      : constraints.maxWidth >= 640
                          ? 2
                          : 1;
                  const gap = 12.0;
                  final width = (constraints.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final m in matches)
                        SizedBox(
                          width: width,
                          child: _ScoreCard(
                            match: m,
                            onTap: () => _open(context, m),
                          ),
                        ),
                    ],
                  );
                },
              ),
          ],
        ],
      ),
    );
  }

  Widget _pill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? AppColors.court : Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? AppColors.court : AppColors.divider,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusChip({
    required IconData icon,
    required String label,
    required bool selected,
    required Color color,
    required VoidCallback onTap,
    double iconSize = 16,
  }) {
    return Material(
      color: selected ? color : Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? color : AppColors.divider),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: iconSize, color: selected ? Colors.white : color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _menu<T>({
    required T value,
    required double width,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return SizedBox(
      width: width,
      child: DropdownButtonFormField<T>(
        // ignore: deprecated_member_use
        value: value,
        isExpanded: true,
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.divider),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.divider),
          ),
        ),
        items: items,
        onChanged: onChanged,
      ),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  final LiveMatch match;
  final VoidCallback onTap;

  const _ScoreCard({required this.match, required this.onTap});

  static const _done = Color(0xFF17803D);
  static const _avatars = [
    AppColors.court,
    Color(0xFF053E68),
    Color(0xFF3D7EAE),
    Color(0xFF4C6F8C),
  ];

  @override
  Widget build(BuildContext context) {
    final m = match;
    final live = m.status == LiveMatchStatus.live;
    final upcoming = m.status == LiveMatchStatus.upcoming;
    final border = live
        ? AppColors.live.withValues(alpha: 0.45)
        : AppColors.divider;
    final fill = live ? const Color(0xFFFFF7F7) : Colors.white;
    final court = m.court.trim().isEmpty ? 'Court —' : m.court.trim();
    final round = m.round.trim().isEmpty ? 'Match' : m.round.trim();
    return Material(
      color: fill,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _statusPill(m.status),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      round,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 13,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    court,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _side(m.teamA, _scoreText(m, sideA: true), upcoming),
              const SizedBox(height: 8),
              _side(m.teamB, _scoreText(m, sideA: false), upcoming),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    upcoming ? Icons.schedule : Icons.sports_tennis,
                    size: 14,
                    color: live ? AppColors.live : AppColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _footer(m),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: live ? AppColors.live : AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusPill(LiveMatchStatus status) {
    final (label, bg, fg) = switch (status) {
      LiveMatchStatus.live => ('LIVE', AppColors.live, Colors.white),
      LiveMatchStatus.upcoming => (
          'Upcoming',
          AppColors.court.withValues(alpha: 0.1),
          AppColors.court,
        ),
      LiveMatchStatus.finished => (
          'Completed',
          _done.withValues(alpha: 0.12),
          _done,
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w800,
          fontSize: 11,
          letterSpacing: status == LiveMatchStatus.live ? 0.4 : 0,
        ),
      ),
    );
  }

  Widget _side(String team, String score, bool upcoming) {
    final initials = _initials(team);
    final color = _avatars[team.hashCode.abs() % _avatars.length];
    final name = LiveMatch.displayNamesOnSide(team).join(' / ');
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Text(
            initials,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            name.isEmpty ? team : name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          constraints: const BoxConstraints(minWidth: 28),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: upcoming ? const Color(0xFFF4F7FB) : const Color(0xFFF3F6FA),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            score,
            style: TextStyle(
              color: upcoming ? AppColors.textSecondary : AppColors.textPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }

  String _scoreText(LiveMatch m, {required bool sideA}) {
    if (m.status == LiveMatchStatus.upcoming) return '–';
    if (m.status == LiveMatchStatus.finished && m.periods.isNotEmpty) {
      var games = 0;
      for (final p in m.periods) {
        final aWins = p.$1 > p.$2;
        if (sideA == aWins) games++;
      }
      return '$games';
    }
    return '${sideA ? m.scoreA : m.scoreB}';
  }

  String _footer(LiveMatch m) {
    final cricket = m.cricket;
    if (cricket != null && cricket.innings.isNotEmpty) {
      return cricket.innings.last.scoreLine();
    }
    if (m.status == LiveMatchStatus.live) {
      return 'Live · Game ${m.periods.length + 1}';
    }
    if (m.status == LiveMatchStatus.finished) {
      return 'Completed';
    }
    return _when(m.startTime);
  }

  String _when(DateTime d) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final suffix = d.hour >= 12 ? 'PM' : 'AM';
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    return '$hour:$minute $suffix · ${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]}';
  }

  String _initials(String team) {
    final names = LiveMatch.displayNamesOnSide(team);
    if (names.length >= 2) {
      return '${_letter(names[0])}${_letter(names[1])}';
    }
    final raw = names.isEmpty ? team.trim() : names.first;
    final parts = raw.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) {
      return '${_letter(parts.first)}${_letter(parts.last)}';
    }
    if (parts.isEmpty) return '?';
    final word = parts.first;
    return word.length >= 2
        ? word.substring(0, 2).toUpperCase()
        : word.toUpperCase();
  }

  String _letter(String value) =>
      value.isEmpty ? '' : value[0].toUpperCase();
}
