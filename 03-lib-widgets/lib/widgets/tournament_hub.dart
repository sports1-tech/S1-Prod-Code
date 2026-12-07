import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/registration_kyc.dart';
import '../models/tournament_models.dart';
import '../services/analytics_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/match_card_dedupe.dart';
import '../utils/match_player_search.dart';
import '../utils/open_match.dart';
import '../utils/player_profile.dart';
import '../utils/seed_labels.dart';
import '../utils/tournament_standings.dart';
import '../pages/knockout_bracket_page.dart';
import 'bwf_knockout_bracket.dart';
import 'common.dart';
import 'live_ui.dart';
import 'match_play_timer.dart';
import 'player_match_search_field.dart';
import 'registration_flow_sheet.dart';
import 'sign_in_dialog.dart';
import 'tournament_public_page.dart' show CategoryPickerSheet;
import 'standing_chart_cards.dart';
import 'tournament_finish_estimator_card.dart';
import 'tournament_rules_box.dart';
import 'tournament_schedule_panel.dart';
import 'tournament_widgets.dart';
import 'venue_maps_link.dart';

enum TournamentHubTab { overview, teams, matches, standing, bracket }

extension TournamentHubTabX on TournamentHubTab {
  String get label => switch (this) {
        TournamentHubTab.overview => 'Overview',
        TournamentHubTab.teams => 'Teams',
        TournamentHubTab.matches => 'Matches',
        TournamentHubTab.standing => 'Standing',
        TournamentHubTab.bracket => 'Bracket',
      };

  IconData get icon => switch (this) {
        TournamentHubTab.overview => Icons.dashboard_outlined,
        TournamentHubTab.teams => Icons.groups_outlined,
        TournamentHubTab.matches => Icons.sports_tennis,
        TournamentHubTab.standing => Icons.leaderboard_outlined,
        TournamentHubTab.bracket => Icons.account_tree_outlined,
      };

  static TournamentHubTab parse(String? raw) =>
      TournamentHubTab.values.firstWhere(
        (t) => t.name == raw,
        orElse: () => TournamentHubTab.overview,
      );
}

/// Score7-style tournament hub — sidebar tabs, round fixtures, standing chart.
class TournamentHub extends StatefulWidget {
  final Tournament tournament;
  final TournamentHubTab initialTab;
  final LeaderboardCategory? initialCategory;

  const TournamentHub({
    super.key,
    required this.tournament,
    this.initialTab = TournamentHubTab.overview,
    this.initialCategory,
  });

  @override
  State<TournamentHub> createState() => _TournamentHubState();
}

class _TournamentHubState extends State<TournamentHub> {
  late TournamentHubTab _tab;
  late LeaderboardCategory _category;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    final tabs = _tabs;
    if (!_playersView && tabs.isNotEmpty && !tabs.contains(_tab)) {
      _tab = tabs.first;
    }
    _category = widget.initialCategory ??
        (widget.tournament.categories.isNotEmpty
            ? widget.tournament.categories.first
            : LeaderboardCategory.mensSingles);
    // Groups may already be finished without a KO bracket (older builds).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      AppState.instance.ensureKnockoutStageFor(
        widget.tournament.id,
        _category,
      );
    });
  }

  bool get _showFixtures => widget.tournament.sport != Sport.badminton;

  /// Players opens on its own; draws switch only between draw views.
  bool get _playersView => widget.initialTab == TournamentHubTab.teams;

  List<TournamentHubTab> get _tabs {
    final t = widget.tournament;
    if (_playersView) return const [];
    return [
      if (_showFixtures) TournamentHubTab.matches,
      if (t.format.usesRoundRobin) TournamentHubTab.standing,
      if (t.format == TournamentFormat.knockout ||
          t.format == TournamentFormat.multistage)
        TournamentHubTab.bracket,
    ];
  }

  void _selectTab(TournamentHubTab tab) {
    setState(() => _tab = tab);
    Router.neglect(
      context,
      () => context.go(
        '/tournament/${widget.tournament.id}?tab=${tab.name}&category=${_category.name}',
      ),
    );
  }

  void _selectCategory(LeaderboardCategory category) {
    setState(() => _category = category);
    AppState.instance.ensureKnockoutStageFor(widget.tournament.id, category);
    Router.neglect(
      context,
      () => context.go(
        '/tournament/${widget.tournament.id}?tab=${_tab.name}&category=${category.name}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tournament;
    final user = AppState.instance.currentUser;
    final isOrganizer = user != null && t.organizerId == user.id;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TournamentHubHeader(tournament: t),
        const SizedBox(height: 16),
        if (!_playersView && t.categories.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _CategoryDropdown(
              categories: t.categories,
              value: _category,
              onChanged: _selectCategory,
            ),
          ),
        if (_tabs.length > 1 || isOrganizer) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (_tabs.length > 1)
                  for (final tab in _tabs)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(tab.label),
                        selected: _tab == tab,
                        onSelected: (_) => _selectTab(tab),
                        selectedColor: AppColors.court.withValues(alpha: 0.15),
                      ),
                    ),
                if (isOrganizer)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: OutlinedButton.icon(
                      onPressed: () => context.go('/organizer/manage/${t.id}'),
                      icon: const Icon(Icons.settings, size: 16),
                      label: const Text('Manage'),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        _tabBody(),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _tabBody() {
    final t = widget.tournament;
    final state = AppState.instance;
    final catMatches = state.matchesForCategory(t.id, _category);

    return switch (_tab) {
      TournamentHubTab.overview => _OverviewTab(tournament: t),
      TournamentHubTab.teams => _TeamsTab(
          tournament: t,
          category: _category,
          onCategoryChanged: _selectCategory,
        ),
      TournamentHubTab.matches => _showFixtures
          ? _MatchesTab(
              category: _category,
              matches: catMatches,
            )
          : _OverviewTab(tournament: t),
      TournamentHubTab.standing => _StandingTab(
          tournament: t,
          category: _category,
          matches: catMatches,
        ),
      TournamentHubTab.bracket => _BracketTab(
          tournament: t,
          category: _category,
          matches: dedupeMatchCards(
            catMatches.where((m) =>
                t.format == TournamentFormat.knockout ||
                m.stage == MatchStage.knockout),
          ),
        ),
    };
  }
}

class _TournamentHubHeader extends StatelessWidget {
  final Tournament tournament;

  const _TournamentHubHeader({required this.tournament});

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    return SoftCard(
      padding: const EdgeInsets.all(24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.court.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(t.sport.icon, color: AppColors.court, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${t.format.label} · ${t.sport.label}',
                  style: TextStyle(
                    color: AppColors.court,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  t.name,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    VenueMapsLink(
                        location: t.location,
                        mapsUrl: t.mapsUrl,
                        compact: true),
                    Text(
                      Fmt.range(t.start, t.end),
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          StatusBadge(t.status),
        ],
      ),
    );
  }
}

class _OverviewTab extends StatelessWidget {
  final Tournament tournament;

  const _OverviewTab({required this.tournament});

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    final user = AppState.instance.currentUser;
    final isOrganizer = user != null && t.organizerId == user.id;
    final ptsLabel = t.format == TournamentFormat.league ? '3 / 0' : '1 / 0';

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 700;
        final details = SoftCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionTitle('Details'),
              const SizedBox(height: 12),
              _DetailRow('Sport', t.sport.label),
              _DetailRow('Format', t.format.label),
              _DetailRow(
                'Categories',
                t.categories.map((c) => c.shortLabel).join(', '),
              ),
              _DetailRow(
                'Entry',
                t.hasPaidEntry ? t.entryFeeLabel : 'Free',
              ),
              _DetailRow('Organizer', t.organizerName),
              const SizedBox(height: 12),
              Text(
                t.description,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  height: 1.45,
                ),
              ),
            ],
          ),
        );
        final settings = SoftCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionTitle('Tournament settings'),
              const SizedBox(height: 12),
              _DetailRow('Number of legs', '1'),
              _DetailRow('Points (Win / Loss)', ptsLabel),
              _DetailRow('Draw', t.drawMode.label),
              const SizedBox(height: 12),
              Text(
                t.format.description,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  height: 1.4,
                  fontSize: 13,
                ),
              ),
              if (t.drawMode == DrawMode.seeded) ...[
                const SizedBox(height: 8),
                Text(
                  t.drawMode.description,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    height: 1.4,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        );

        return Column(
          children: [
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: details),
                  const SizedBox(width: 16),
                  Expanded(child: settings),
                ],
              )
            else ...[
              details,
              const SizedBox(height: 16),
              settings,
            ],
            const SizedBox(height: 16),
            TournamentScheduleCard(tournament: t),
            if (t.publishedSchedule.isNotEmpty) const SizedBox(height: 16),
            TournamentRulesCard(rules: t.rules),
            if (t.rules.trim().isNotEmpty) const SizedBox(height: 16),
            TournamentFinishEstimatorCard(tournament: t),
            const SizedBox(height: 16),
            if (t.status == TournamentStatus.draft)
              SoftCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SectionTitle('Registration'),
                    const SizedBox(height: 8),
                    Text(
                      isOrganizer
                          ? 'This tournament is still a draft. Publish it from Manage to open registration.'
                          : 'Registration is not open yet.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              )
            else if (!t.acceptsRegistration)
              SoftCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SectionTitle('Registration'),
                    const SizedBox(height: 8),
                    Text(
                      t.status == TournamentStatus.live
                          ? 'Registration is closed. This tournament is live.'
                          : 'Registration is closed.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              )
            else
              SoftCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isOrganizer) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: AppColors.court.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.court.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Text(
                          'You are the organizer — you can still register yourself as a player below.',
                          style: TextStyle(
                            color: AppColors.navy,
                            fontSize: 13,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                    CategoryRegistrationBlock(
                      tournament: t,
                      userId: user?.id,
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CategoryDropdown extends StatelessWidget {
  final List<LeaderboardCategory> categories;
  final LeaderboardCategory value;
  final ValueChanged<LeaderboardCategory> onChanged;

  const _CategoryDropdown({
    required this.categories,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final selected = categories.contains(value) ? value : categories.first;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: DropdownButtonFormField<LeaderboardCategory>(
        value: selected,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: 'Category',
          isDense: true,
          filled: true,
          fillColor: AppColors.surface,
          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          border: OutlineInputBorder(),
        ),
        items: [
          for (final c in categories)
            DropdownMenuItem(
              value: c,
              child: Text(
                '${c.shortLabel} · ${c.label}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: categories.length > 1
            ? (c) {
                if (c != null) onChanged(c);
              }
            : null,
      ),
    );
  }
}

class _TeamsTab extends StatelessWidget {
  final Tournament tournament;
  final LeaderboardCategory category;
  final ValueChanged<LeaderboardCategory> onCategoryChanged;

  const _TeamsTab({
    required this.tournament,
    required this.category,
    required this.onCategoryChanged,
  });

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final t = tournament;
    final categories = t.categories.isNotEmpty
        ? t.categories
        : <LeaderboardCategory>[category];
    final selected =
        categories.contains(category) ? category : categories.first;
    final entrants = state.confirmedRegistrationsForCategory(t.id, selected);

    return SoftCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: _SectionTitle('Teams & players'),
              ),
              if (categories.length > 1)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 220),
                  child: DropdownButtonFormField<LeaderboardCategory>(
                    value: selected,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final c in categories)
                        DropdownMenuItem(
                          value: c,
                          child: Text(
                            '${c.shortLabel} · ${c.label}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (c) {
                      if (c != null) onCategoryChanged(c);
                    },
                  ),
                )
              else
                Text(
                  selected.shortLabel,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.court,
                    fontSize: 13,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            selected.label,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 16),
          if (entrants.isEmpty)
            Text(
              'No entrants yet in this category',
              style: TextStyle(color: AppColors.textSecondary),
            )
          else
            for (var i = 0; i < entrants.length; i++)
              _TeamRow(
                rank: i + 1,
                players: [
                  for (final n in [
                    entrants[i].playerName,
                    if (selected.isDoubles) entrants[i].partnerName ?? '',
                  ])
                    if (n.trim().isNotEmpty)
                      (
                        name: n.trim(),
                        key: state.playerKeyFor(t.id, selected, n),
                      ),
                ],
                seed: entrants[i].seed,
              ),
        ],
      ),
    );
  }
}

class _TeamRow extends StatelessWidget {
  final int rank;
  final List<({String name, String key})> players;
  final int? seed;

  const _TeamRow({required this.rank, required this.players, this.seed});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '$rank',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          if (seed != null) ...[
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.court.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'S$seed',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                  color: AppColors.court,
                ),
              ),
            ),
          ],
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (var i = 0; i < players.length; i++) ...[
                  if (i > 0)
                    const Text(
                      ' / ',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  InkWell(
                    onTap: () => context.go(playerStatsPath(players[i].key)),
                    child: Text(
                      players[i].name,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                        decoration: TextDecoration.underline,
                        decorationColor: Color(0x55000000),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Icon(Icons.chevron_right,
              size: 18, color: AppColors.textSecondary),
        ],
      ),
    );
  }
}

class _MatchesTab extends StatefulWidget {
  final LeaderboardCategory category;
  final List<LiveMatch> matches;

  const _MatchesTab({
    required this.category,
    required this.matches,
  });

  @override
  State<_MatchesTab> createState() => _MatchesTabState();
}

class _MatchesTabState extends State<_MatchesTab> {
  final _playerSearch = TextEditingController();
  String _playerQuery = '';
  bool _finishedOpen = false;

  @override
  void dispose() {
    _playerSearch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final category = widget.category;
    final matches = widget.matches;
    final visible = matchesForPlayerQuery(matches, _playerQuery);
    final live = dedupeMatchCards(
      visible.where((m) => m.status == LiveMatchStatus.live).toList(),
    );
    final upcoming = dedupeMatchCards(
      visible.where((m) => m.status == LiveMatchStatus.upcoming).toList(),
    );
    final finished = dedupeMatchCards(
      visible.where((m) => m.status == LiveMatchStatus.finished).toList(),
    );

    return SoftCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle('Matches · ${category.shortLabel}'),
          const SizedBox(height: 16),
          if (matches.isEmpty)
            const EmptyStateBox(
              'No fixtures yet.\nThe organizer generates the schedule from confirmed entrants.',
            )
          else ...[
            PlayerMatchSearchField(
              controller: _playerSearch,
              onChanged: (v) => setState(() => _playerQuery = v),
            ),
            const SizedBox(height: 16),
            if (visible.isEmpty)
              EmptyStateBox('No match found for "${_playerQuery.trim()}".')
            else ...[
              _StatusMatchSection(
                title: 'In play',
                icon: Icons.circle,
                iconColor: AppColors.live,
                count: live.length,
                emptyMessage: 'No matches in play right now.',
                matches: live,
                emphasizeLive: true,
              ),
              const SizedBox(height: 18),
              _StatusMatchSection(
                title: 'Upcoming',
                icon: Icons.schedule,
                iconColor: AppColors.blue,
                count: upcoming.length,
                emptyMessage: 'No upcoming matches scheduled.',
                matches: upcoming,
              ),
              if (finished.isNotEmpty) ...[
                const SizedBox(height: 18),
                _FinishedMatchesAccordion(
                  matches: finished,
                  expanded: _finishedOpen,
                  onToggle: () =>
                      setState(() => _finishedOpen = !_finishedOpen),
                ),
              ],
            ],
          ],
        ],
      ),
    );
  }
}

class _StatusMatchSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconColor;
  final int count;
  final String emptyMessage;
  final List<LiveMatch> matches;
  final bool emphasizeLive;

  const _StatusMatchSection({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.count,
    required this.emptyMessage,
    required this.matches,
    this.emphasizeLive = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 12, color: iconColor),
            const SizedBox(width: 8),
            Text(
              title.toUpperCase(),
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 12,
                letterSpacing: 0.8,
                color: emphasizeLive ? AppColors.live : AppColors.navy,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  color: iconColor,
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Divider(height: 1, color: AppColors.divider),
        const SizedBox(height: 12),
        if (matches.isEmpty)
          Text(
            emptyMessage,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.35,
            ),
          )
        else
          _MatchCardWrap(matches: matches),
      ],
    );
  }
}

class _FinishedMatchesAccordion extends StatelessWidget {
  final List<LiveMatch> matches;
  final bool expanded;
  final VoidCallback onToggle;

  const _FinishedMatchesAccordion({
    required this.matches,
    required this.expanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Material(
          color: AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    color: AppColors.navy,
                    size: 22,
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.check_circle_outline,
                      size: 16, color: AppColors.textSecondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Finished matches · ${matches.length}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                  Text(
                    expanded ? 'Hide' : 'Tap to expand',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (expanded) ...[
          const SizedBox(height: 12),
          _FinishedMatchList(matches: matches),
        ],
      ],
    );
  }
}

class _FinishedMatchList extends StatelessWidget {
  final List<LiveMatch> matches;

  const _FinishedMatchList({required this.matches});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < matches.length; i++) ...[
          _FinishedMatchRow(
            match: matches[i],
            onTap: () => openMatchScoreboard(context, matches[i].id),
          ),
          if (i < matches.length - 1)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Divider(height: 1, color: AppColors.divider),
            ),
        ],
      ],
    );
  }
}

class _FinishedMatchRow extends StatelessWidget {
  final LiveMatch match;
  final VoidCallback onTap;

  const _FinishedMatchRow({required this.match, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final aWon = match.sideAWon == true;
    final bWon = match.sideAWon == false;
    final winner = aWon
        ? match.teamA
        : bWon
            ? match.teamB
            : null;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    match.teamA,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: aWon ? AppColors.navy : AppColors.textSecondary,
                    ),
                  ),
                ),
                Text(
                  '${match.gamesA}',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    color: aWon ? AppColors.court : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    match.teamB,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: bWon ? AppColors.navy : AppColors.textSecondary,
                    ),
                  ),
                ),
                Text(
                  '${match.gamesB}',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                    color: bWon ? AppColors.court : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            if (winner != null) ...[
              const SizedBox(height: 6),
              Text(
                'Winner: $winner',
                style: TextStyle(
                  color: AppColors.court,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MatchCardWrap extends StatelessWidget {
  final List<LiveMatch> matches;

  const _MatchCardWrap({required this.matches});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 900
            ? 4
            : (constraints.maxWidth >= 600 ? 3 : 1);
        final gap = 12.0;
        final w = (constraints.maxWidth - (cols - 1) * gap) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final m in matches)
              SizedBox(
                key: ValueKey('hub-match-${m.id}'),
                width: w,
                child: Score7MatchCard(
                  match: m,
                  onTap: () => openMatchScoreboard(context, m.id),
                ),
              ),
          ],
        );
      },
    );
  }
}

class Score7MatchCard extends StatelessWidget {
  final LiveMatch match;
  final VoidCallback? onTap;

  const Score7MatchCard({super.key, required this.match, this.onTap});

  @override
  Widget build(BuildContext context) {
    final live = match.status == LiveMatchStatus.live;
    final done = match.status == LiveMatchStatus.finished;
    final aWon = match.sideAWon;
    final open = onTap ?? () => openMatchScoreboard(context, match.id);

    return InkWell(
      key: ValueKey('score7-${match.id}'),
      onTap: open,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color:
                live ? AppColors.live : AppColors.court.withValues(alpha: 0.5),
            width: live ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            _MatchSide(
              names: LiveMatch.displayNamesOnSide(match.teamA),
              seedLabel: SeedLabels.labeledMatchSide(match, match.teamA),
              score: done || live ? '${match.gamesA}' : null,
              highlight: done && aWon == true,
              dim: done && aWon == false,
            ),
            Divider(height: 1, color: AppColors.divider),
            _MatchSide(
              names: LiveMatch.displayNamesOnSide(match.teamB),
              seedLabel: SeedLabels.labeledMatchSide(match, match.teamB),
              score: done || live ? '${match.gamesB}' : null,
              highlight: done && aWon == false,
              dim: done && aWon == true,
            ),
            if (match.playedStartedAt != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(live ? 0 : 9),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (match.venueName().isNotEmpty) ...[
                      Text(
                        [
                          match.venueName(),
                          if (match.court.trim().isNotEmpty) match.court.trim(),
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.navy,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      match.umpireDisplayLabel,
                      style: TextStyle(
                        color: match.hasUmpire
                            ? AppColors.court
                            : AppColors.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    MatchPlayTimerText(
                      match: match,
                      compact: true,
                      showSets: done || live,
                    ),
                  ],
                ),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(live ? 0 : 9),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (match.venueName().isNotEmpty) ...[
                      Text(
                        [
                          match.venueName(),
                          if (match.court.trim().isNotEmpty) match.court.trim(),
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.navy,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      match.umpireDisplayLabel,
                      style: TextStyle(
                        color: match.hasUmpire
                            ? AppColors.court
                            : AppColors.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            if (live)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 4),
                decoration: const BoxDecoration(
                  color: LiveUi.live,
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(9),
                  ),
                ),
                alignment: Alignment.center,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LiveDot(size: 6),
                    SizedBox(width: 6),
                    Text(
                      'LIVE',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 10,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MatchSide extends StatelessWidget {
  final List<String> names;
  final String seedLabel;
  final String? score;
  final bool highlight;
  final bool dim;

  const _MatchSide({
    required this.names,
    required this.seedLabel,
    this.score,
    this.highlight = false,
    this.dim = false,
  });

  @override
  Widget build(BuildContext context) {
    final lines = names.length >= 2 ? names : [seedLabel];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < lines.length; i++)
                  Text(
                    i == 0 && names.length >= 2
                        ? seedLabel.contains('·')
                            ? '${seedLabel.split('·').first.trim()} · ${lines[i]}'
                            : lines[i]
                        : lines[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
                      fontSize: 13,
                      color: dim ? AppColors.textSecondary : AppColors.navy,
                      decoration: dim ? TextDecoration.lineThrough : null,
                    ),
                  ),
              ],
            ),
          ),
          if (score != null)
            Text(
              score!,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: highlight ? AppColors.court : AppColors.navy,
              ),
            ),
        ],
      ),
    );
  }
}

class _StandingTab extends StatelessWidget {
  final Tournament tournament;
  final LeaderboardCategory category;
  final List<LiveMatch> matches;

  const _StandingTab({
    required this.tournament,
    required this.category,
    required this.matches,
  });

  @override
  Widget build(BuildContext context) {
    final groupStandings = computeGroupStandings(
      matches: matches,
      category: category,
      format: tournament.format == TournamentFormat.league
          ? TournamentFormat.league
          : TournamentFormat.roundRobin,
    );
    final hasGroups =
        groupStandings.length > 1 || !groupStandings.containsKey('All');
    final empty = groupStandings.values.every((rows) => rows.isEmpty);
    final standingTitle = switch (tournament.format) {
      TournamentFormat.league => 'League standing · ${category.shortLabel}',
      TournamentFormat.multistage => 'Group standings · ${category.shortLabel}',
      _ => 'Round robin standing · ${category.shortLabel}',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!empty && (hasGroups || groupStandings.containsKey('All'))) ...[
          SoftCard(
            padding: const EdgeInsets.all(20),
            child: GroupToppersSummary(
              groupStandings: groupStandings,
              league: tournament.format == TournamentFormat.league,
            ),
          ),
          const SizedBox(height: 16),
        ],
        SoftCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SectionTitle(standingTitle),
              const SizedBox(height: 16),
              if (empty)
                const EmptyStateBox('Standings appear once matches are played.')
              else ...[
                if (hasGroups) ...[
                  Text(
                    'Full standings',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final entry in groupStandings.entries) ...[
                    _StandingTableBlock(
                      title: entry.key == 'All' ? null : 'Group ${entry.key}',
                      rows: entry.value,
                      league: tournament.format == TournamentFormat.league,
                    ),
                    const SizedBox(height: 16),
                  ],
                ] else
                  _StandingTableBlock(
                    rows: groupStandings.values.first,
                    league: tournament.format == TournamentFormat.league,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StandingTableBlock extends StatelessWidget {
  final String? title;
  final List<FormatStandingRow> rows;
  final bool league;

  const _StandingTableBlock({
    this.title,
    required this.rows,
    this.league = false,
  });

  @override
  Widget build(BuildContext context) {
    return StandingChartGrid(
      title: title,
      rows: rows,
      league: league,
    );
  }
}

class _BracketTab extends StatefulWidget {
  final Tournament tournament;
  final LeaderboardCategory category;
  final List<LiveMatch> matches;

  const _BracketTab({
    required this.tournament,
    required this.category,
    required this.matches,
  });

  @override
  State<_BracketTab> createState() => _BracketTabState();
}

class _BracketTabState extends State<_BracketTab> {
  String? _healError;
  bool _healing = false;
  final _playerSearch = TextEditingController();
  String _playerQuery = '';

  @override
  void initState() {
    super.initState();
    _tryHealBracket();
  }

  @override
  void dispose() {
    _playerSearch.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _BracketTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.category != widget.category ||
        oldWidget.matches.isEmpty != widget.matches.isEmpty) {
      _tryHealBracket();
    }
  }

  void _tryHealBracket() {
    if (widget.matches.isNotEmpty) return;
    if (widget.tournament.format != TournamentFormat.multistage) return;
    if (_healing) return;
    _healing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final created = AppState.instance.ensureKnockoutStageFor(
        widget.tournament.id,
        widget.category,
      );
      if (!mounted) return;
      final hasKo = AppState.instance
          .matchesForCategory(widget.tournament.id, widget.category)
          .any((m) => m.autoGenerated && m.stage == MatchStage.knockout);
      setState(() {
        _healing = false;
        if (created || hasKo) {
          _healError = null;
        } else {
          final groupMatches = AppState.instance
              .matchesForCategory(widget.tournament.id, widget.category)
              .where((m) => m.stage == MatchStage.group)
              .toList();
          if (!groupStageComplete(groupMatches)) {
            _healError =
                'Finish all group matches first — then quarters, semis, and the final appear here.';
          } else {
            _healError =
                'Could not build the knockout bracket from group standings. Open Manage and tap Generate knockout stage.';
          }
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final matches = widget.matches;
    final tournament = widget.tournament;
    final category = widget.category;

    final groupStandings = tournament.format == TournamentFormat.multistage
        ? computeGroupStandings(
            matches:
                AppState.instance.matchesForCategory(tournament.id, category),
            category: category,
            format: TournamentFormat.roundRobin,
          )
        : const <String, List<FormatStandingRow>>{};
    final showToppers = groupStandings.values.any((rows) => rows.isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showToppers) ...[
          SoftCard(
            padding: const EdgeInsets.all(20),
            child: GroupToppersSummary(
              groupStandings: groupStandings,
              league: false,
            ),
          ),
          const SizedBox(height: 16),
        ],
        SoftCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 4,
                    height: 22,
                    decoration: BoxDecoration(
                      color: AppColors.court,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Knockout bracket · ${category.shortLabel}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                  KnockoutBracketExpandButton(
                    tournamentId: tournament.id,
                    category: category,
                    title: 'Knockout bracket',
                    enabled: matches.isNotEmpty,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'BWF single-elimination draw — winners advance on the lines.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 16),
              if (matches.isEmpty)
                EmptyStateBox(
                  _healing
                      ? 'Building knockout bracket from group standings…'
                      : (_healError ??
                          (tournament.format == TournamentFormat.multistage
                              ? 'Knockout bracket appears when all group matches are finished '
                                  '(quarters, semis, and final are created from group standings).'
                              : 'Bracket appears once fixtures are generated.')),
                )
              else ...[
                PlayerMatchSearchField(
                  controller: _playerSearch,
                  onChanged: (v) => setState(() => _playerQuery = v),
                ),
                const SizedBox(height: 16),
                BwfKnockoutBracket(
                  matches: matches,
                  highlightQuery: _playerQuery,
                  onMatchTap: (m) => openMatchScoreboard(context, m.id),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 22,
          decoration: BoxDecoration(
            color: AppColors.court,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          text,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 16,
            color: AppColors.navy,
          ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

/// Public registration block — one row per category.
class CategoryRegistrationBlock extends StatelessWidget {
  final Tournament tournament;
  final String? userId;

  const CategoryRegistrationBlock({
    super.key,
    required this.tournament,
    this.userId,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionTitle('Register'),
        const SizedBox(height: 12),
        for (final c in tournament.categories) ...[
          _CategoryRegRow(
            tournament: tournament,
            category: c,
            userId: userId,
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _CategoryRegRow extends StatelessWidget {
  final Tournament tournament;
  final LeaderboardCategory category;
  final String? userId;

  const _CategoryRegRow({
    required this.tournament,
    required this.category,
    this.userId,
  });

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final left = state.categorySlotsLeft(tournament.id, category);
    final full = left <= 0;
    final reg = userId == null
        ? null
        : state.registrationFor(tournament.id, userId!, category: category);
    final confirmed = reg?.isConfirmed ?? false;
    final onWaitlist = reg?.onWaitlist ?? false;
    final pending = reg?.paymentStatus == PaymentStatus.pending;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(category.label,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                if (full)
                  Text(
                    tournament.waitlistEnabled ? 'Waitlist open' : 'Full',
                    style: TextStyle(
                        color: AppColors.textSecondary, fontSize: 12),
                  ),
                if (tournament.scheduleFor(category) != null)
                  Text(
                    Fmt.scheduleWhen(
                        tournament.scheduleFor(category)!.startsAt),
                    style: TextStyle(
                      color: AppColors.court,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          if (userId == null)
            TextButton(
              onPressed: () => showContinueWithGoogleDialog(context),
              child: const Text('Sign in', style: TextStyle(fontSize: 12)),
            )
          else if (!tournament.acceptsRegistration)
            Text(
              'Closed',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            )
          else if (confirmed)
            Icon(Icons.check_circle, color: AppColors.court)
          else if (onWaitlist)
            const Text('Waitlist',
                style: TextStyle(
                  color: Color(0xFF1D4ED8),
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ))
          else if (pending)
            Text('Pending',
                style: TextStyle(color: AppColors.orange, fontSize: 12))
          else
            OutlinedButton(
              onPressed: full && !tournament.waitlistEnabled
                  ? null
                  : () async {
                      unawaited(AnalyticsService.instance.logRegisterClick(
                        tournamentId: tournament.id,
                        tournamentName: tournament.name,
                        source: 'tournament_hub',
                      ));
                      if (AppState.instance.currentUser == null) {
                        final signedIn =
                            await showContinueWithGoogleDialog(context);
                        if (!signedIn || !context.mounted) return;
                      }
                      final chosen = await CategoryPickerSheet.show(
                        context,
                        tournament,
                        initial: category,
                      );
                      if (chosen == null ||
                          chosen.isEmpty ||
                          !context.mounted) {
                        return;
                      }
                      final ok = await RegistrationFlow.show(
                        context,
                        tournament,
                        categories: chosen,
                        onReviseCategories: (current) =>
                            CategoryPickerSheet.show(
                          context,
                          tournament,
                          initiallySelected: current,
                        ),
                      );
                      if (ok || !context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Not completed')),
                      );
                    },
              child: Text(
                full
                    ? (tournament.waitlistEnabled ? 'Join waitlist' : 'Full')
                    : 'Register',
              ),
            ),
        ],
      ),
    );
  }
}
