import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/match_card_dedupe.dart';
import '../utils/match_clock.dart';
import '../utils/open_match.dart';
import '../widgets/app_shell.dart';
import '../widgets/common.dart';
import '../widgets/live_ui.dart';
import '../widgets/live_tournament_view.dart';
import '../widgets/tournament_widgets.dart';

/// Live tournaments — list of tournaments in play, or match scores for one.
class LiveScoresPage extends StatelessWidget {
  /// When set, shows every match for this tournament instead of the list.
  final String? tournamentId;
  final String? initialTab;

  const LiveScoresPage({super.key, this.tournamentId, this.initialTab});

  @override
  Widget build(BuildContext context) {
    final tid = tournamentId;
    if (tid != null && tid.isNotEmpty) {
      return AppScaffold(
        fillViewport: true,
        body: LiveTournamentView(
          key: ValueKey('live-$tid-$initialTab'),
          tournamentId: tid,
          initialTab: LiveTabX.parse(initialTab),
        ),
      );
    }
    return AppScaffold(
      body: ListenableBuilder(
        listenable: AppState.instance,
        builder: (context, _) => const _LiveTournamentsList(),
      ),
    );
  }
}

class _LiveTournamentsList extends StatelessWidget {
  const _LiveTournamentsList();

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final events = state.liveEventTournaments();

    return PageWidth(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SoftCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Live Tournaments',
                      style:
                          Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                    ),
                    const SizedBox(width: 12),
                    if (events.isNotEmpty)
                      const StatusBadge(TournamentStatus.live),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Open a tournament to see live scores. Scores update when the organizer taps points.',
                  style:
                      TextStyle(color: AppColors.textSecondary, height: 1.45),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Tournaments in play',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.live.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${events.length}',
                        style: const TextStyle(
                          color: AppColors.live,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (events.isNotEmpty)
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final cross = constraints.maxWidth >= 720
                          ? 3
                          : (constraints.maxWidth >= 480 ? 2 : 1);
                      return GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: events.length,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cross,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          childAspectRatio: cross == 1 ? 3.2 : 2.4,
                        ),
                        itemBuilder: (context, i) {
                          final e = events[i];
                          return LiveTournamentCard(
                            tournament: e.tournament,
                            liveCount: e.live.length,
                            upcomingCount: e.upcomingCount,
                            onTap: () => context.go('/live/${e.tournament.id}'),
                          );
                        },
                      );
                    },
                  )
                else if (!state.liveScoresReady)
                  const EmptyStateBox(
                    'Connecting to live tournaments…',
                  )
                else
                  const EmptyStateBox(
                    'No tournaments in play. When an organizer starts scoring, the tournament appears here.',
                  ),
              ],
            ),
          ),
          const SizedBox(height: 36),
        ],
      ),
    );
  }
}

class _TournamentLiveView extends StatefulWidget {
  final String tournamentId;

  const _TournamentLiveView({required this.tournamentId});

  @override
  State<_TournamentLiveView> createState() => _TournamentLiveViewState();
}

class _TournamentLiveViewState extends State<_TournamentLiveView> {
  bool _finishedOpen = false;

  String get tournamentId => widget.tournamentId;

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    final t = state.tournamentById(tournamentId);
    if (t == null) {
      return PageWidth(
        child: SoftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Tournament not found'),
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

    final all = state.matchesFor(tournamentId).toList();
    final live = all.where((m) => m.status == LiveMatchStatus.live).toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final upcoming = all
        .where((m) => m.status == LiveMatchStatus.upcoming)
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final finished = all
        .where((m) => m.status == LiveMatchStatus.finished)
        .toList()
      ..sort((a, b) => b.startTime.compareTo(a.startTime));

    final teamCount = _teamCount(state, tournamentId, all);
    final lastUpdated = _lastUpdatedAt(all);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _LiveTournamentHero(
          tournament: t,
          isLive: live.isNotEmpty || t.status == TournamentStatus.live,
          finishedCount: finished.length,
          teamCount: teamCount,
          lastUpdated: lastUpdated,
        ),
        PageWidth(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _InPlaySection(
                matches: live,
                location: t.location,
              ),
              const SizedBox(height: 16),
              _MatchSection(
                title: 'Starting soon',
                color: AppColors.blue,
                matches: upcoming,
                sport: t.sport,
                emptyMessage: 'No upcoming matches scheduled',
              ),
              if (finished.isNotEmpty) ...[
                const SizedBox(height: 16),
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InkWell(
                        onTap: () =>
                            setState(() => _finishedOpen = !_finishedOpen),
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Icon(
                                _finishedOpen
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                color: AppColors.navy,
                              ),
                              const SizedBox(width: 4),
                              const Text(
                                'Finished',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.textSecondary
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  '${finished.length}',
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Text(
                                _finishedOpen ? 'Hide' : 'Tap to expand',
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
                      if (_finishedOpen) ...[
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final cols = constraints.maxWidth >= 760 ? 2 : 1;
                            final width =
                                (constraints.maxWidth - (cols - 1) * 12) / cols;
                            return Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              children: [
                                for (final m in dedupeMatchCards(finished))
                                  SizedBox(
                                    key: ValueKey('live-card-${m.id}'),
                                    width: width,
                                    child: LiveScoreTile(
                                      match: m,
                                      sport: t.sport,
                                      tournamentName: '',
                                      onTap: () =>
                                          openMatchScoreboard(context, m.id),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 36),
            ],
          ),
        ),
      ],
    );
  }
}

int _teamCount(AppState state, String tournamentId, List<LiveMatch> matches) {
  final registered = state.confirmedRegistrationsFor(tournamentId);
  if (registered > 0) return registered;
  final names = <String>{};
  for (final m in matches) {
    if (!LiveMatch.isPlaceholderSide(m.teamA)) names.add(m.teamA.trim());
    if (!LiveMatch.isPlaceholderSide(m.teamB)) names.add(m.teamB.trim());
  }
  return names.length;
}

DateTime? _lastUpdatedAt(List<LiveMatch> matches) {
  DateTime? latest;
  void consider(DateTime? value) {
    if (value == null) return;
    if (latest == null || value.isAfter(latest!)) latest = value;
  }

  for (final m in matches) {
    consider(m.playedEndedAt);
    consider(m.currentSetStartedAt);
    consider(m.playedStartedAt);
    if (m.pointLog.isNotEmpty) consider(m.pointLog.last.at);
    consider(m.startTime);
  }
  return latest;
}

String _lastUpdatedLabel(DateTime? at) {
  if (at == null) return '—';
  final local = at.toLocal();
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(local.year, local.month, local.day);
  if (day == today) return 'Today';
  if (day == today.subtract(const Duration(days: 1))) return 'Yesterday';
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
    'Dec',
  ];
  return '${local.day} ${months[local.month - 1]}';
}

class _LiveTournamentHero extends StatelessWidget {
  final Tournament tournament;
  final bool isLive;
  final int finishedCount;
  final int teamCount;
  final DateTime? lastUpdated;

  const _LiveTournamentHero({
    required this.tournament,
    required this.isLive,
    required this.finishedCount,
    required this.teamCount,
    required this.lastUpdated,
  });

  @override
  Widget build(BuildContext context) {
    final location = tournament.location.trim();

    return Column(
      children: [
        ClipRRect(
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(28),
          ),
          child: SizedBox(
            width: double.infinity,
            height: 320,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Color(0xFF05080A)),
                const Image(
                  image: AssetImage(
                    'assets/images/live_tournament_shuttle_hero.webp',
                  ),
                  fit: BoxFit.cover,
                  alignment: Alignment(0.72, 0.28),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Color(0xF205080A),
                        Color(0x9905080A),
                        Color(0x1A05080A),
                        Color(0x00000000),
                      ],
                      stops: [0, 0.36, 0.62, 1],
                    ),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x3305080A),
                        Color(0x00000000),
                        Color(0x6605080A),
                      ],
                      stops: [0, 0.5, 1],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 36),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          InkWell(
                            onTap: () => AppBackButton.goBack(
                              context,
                              fallback: '/live',
                            ),
                            borderRadius: BorderRadius.circular(20),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 8,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.arrow_back,
                                    size: 18,
                                    color: Colors.white.withValues(alpha: 0.9),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'All live tournaments',
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.9),
                                      fontWeight: FontWeight.w500,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (isLive) const _HeroLivePill(),
                        ],
                      ),
                      const Spacer(),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: Text(
                          tournament.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 34,
                            height: 1.05,
                            letterSpacing: -0.8,
                          ),
                        ),
                      ),
                      if (location.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Icon(
                              Icons.location_on_outlined,
                              size: 16,
                              color: Colors.white.withValues(alpha: 0.72),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                location,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.72),
                                  fontWeight: FontWeight.w400,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 18),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          _HeroChip(
                            icon: Icons.grid_view_rounded,
                            label: '$finishedCount finished',
                          ),
                          _HeroChip(
                            icon: Icons.emoji_events_outlined,
                            label: 'Tournament hub',
                            onTap: () =>
                                context.go('/tournament/${tournament.id}'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Transform.translate(
          offset: const Offset(0, -32),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _TournamentSummaryCard(
                  teamCount: teamCount,
                  courtCount: tournament.courtCount.clamp(1, 12),
                  finishedCount: finishedCount,
                  lastUpdated: _lastUpdatedLabel(lastUpdated),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HeroLivePill extends StatelessWidget {
  const _HeroLivePill();

  @override
  Widget build(BuildContext context) {
    return const LiveBadge(label: 'LIVE', fontSize: 13);
  }
}

class _HeroChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _HeroChip({
    required this.icon,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final child = ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: AppColors.surface.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withValues(alpha: 0.32)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: Colors.white),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (onTap == null) return child;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: child,
      ),
    );
  }
}

class _TournamentSummaryCard extends StatelessWidget {
  final int teamCount;
  final int courtCount;
  final int finishedCount;
  final String lastUpdated;

  const _TournamentSummaryCard({
    required this.teamCount,
    required this.courtCount,
    required this.finishedCount,
    required this.lastUpdated,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 22),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stats = [
            _SummaryStat(
              icon: Icons.groups_outlined,
              color: AppColors.court,
              value: '$teamCount',
              label: 'Teams',
            ),
            _SummaryStat(
              icon: Icons.sports_tennis,
              color: AppColors.court,
              value: '$courtCount',
              label: 'Courts',
            ),
            _SummaryStat(
              icon: Icons.emoji_events_outlined,
              color: AppColors.court,
              value: '$finishedCount',
              label: 'Finished',
            ),
            _SummaryStat(
              icon: Icons.calendar_today_outlined,
              color: AppColors.court,
              value: lastUpdated,
              label: 'Last Updated',
            ),
          ];
          if (constraints.maxWidth < 520) {
            return Column(
              children: [
                Row(children: [stats[0], stats[1]]),
                const SizedBox(height: 16),
                Row(children: [stats[2], stats[3]]),
              ],
            );
          }
          return Row(children: stats);
        },
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final String label;

  const _SummaryStat({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 22, color: color),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w900,
              fontSize: 20,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _InPlaySection extends StatelessWidget {
  final List<LiveMatch> matches;
  final String location;

  const _InPlaySection({required this.matches, required this.location});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.circle, size: 10, color: AppColors.live),
            SizedBox(width: 8),
            Text(
              'In play',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 18,
                color: AppColors.navy,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          'Live matches happening right now',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 12),
        if (matches.isEmpty)
          SoftCard(
            child: Text(
              'No matches in play right now.',
              style: TextStyle(color: AppColors.textSecondary, height: 1.4),
            ),
          )
        else
          for (final m in dedupeMatchCards(matches)) ...[
            InPlayMatchCard(match: m, location: location),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class InPlayMatchCard extends StatefulWidget {
  final LiveMatch match;
  final String location;

  const InPlayMatchCard({
    super.key,
    required this.match,
    required this.location,
  });

  @override
  State<InPlayMatchCard> createState() => _InPlayMatchCardState();
}

class _InPlayMatchCardState extends State<InPlayMatchCard> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    final sets = m.setScoresForDisplay;
    final place = [
      if (m.venueName(tournamentLocation: widget.location).isNotEmpty)
        m.venueName(tournamentLocation: widget.location),
      if (m.court.trim().isNotEmpty) m.court.trim(),
    ].join(' · ');
    final gameLabel = m.periodLabel.trim().isNotEmpty
        ? m.periodLabel.trim()
        : 'Game ${m.currentSetNumber}';

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE6EAF0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            color: const Color(0xFF0E2A22),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(Icons.stadium_outlined,
                        size: 14, color: Colors.white70),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        place.isEmpty ? 'Court' : place,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const LiveBadge(label: 'LIVE', fontSize: 10.5),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(Icons.emoji_events_outlined,
                        size: 14, color: Color(0xFFFDE68A)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        m.umpireDisplayLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => openMatchScoreboard(context, m.id),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF16A34A),
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text(
                        'Watch Live',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              children: [
                Row(
                  children: [
                    const Spacer(),
                    _ColLabel('SETS'),
                    const SizedBox(width: 8),
                    _ColLabel(gameLabel.toUpperCase(), accent: true),
                  ],
                ),
                const SizedBox(height: 8),
                _PlayerScoreLine(
                  name: m.teamA,
                  sets: m.liveSetsA,
                  points: m.scoreA,
                  accent: const Color(0xFF16A34A),
                ),
                Divider(height: 18, color: AppColors.divider),
                _PlayerScoreLine(
                  name: m.teamB,
                  sets: m.liveSetsB,
                  points: m.scoreB,
                  accent: AppColors.live,
                ),
                if (sets.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (var i = 0; i < sets.length; i++)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: i == sets.length - 1
                                ? const Color(0xFFFEE2E2)
                                : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'G${i + 1}  ${sets[i].$1}–${sets[i].$2}',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              color: i == sets.length - 1
                                  ? const Color(0xFFB91C1C)
                                  : AppColors.navy,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Sets ${m.liveSetsA}–${m.liveSetsB}  ·  $gameLabel',
                    style: TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (m.playedStartedAt != null) ...[
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      m.matchPlaySummary(),
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ColLabel extends StatelessWidget {
  final String text;
  final bool accent;
  const _ColLabel(this.text, {this.accent = false});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: accent ? AppColors.live : AppColors.textSecondary,
          fontWeight: FontWeight.w800,
          fontSize: 10,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _PlayerScoreLine extends StatelessWidget {
  final String name;
  final int sets;
  final int points;
  final Color accent;

  const _PlayerScoreLine({
    required this.name,
    required this.sets,
    required this.points,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.circle, size: 8, color: accent),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: AppColors.navy,
            ),
          ),
        ),
        SizedBox(
          width: 64,
          child: Text(
            '$sets',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 22,
              color: AppColors.navy,
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 64,
          child: Text(
            '$points',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 22,
              color: accent,
            ),
          ),
        ),
      ],
    );
  }
}

class _MatchSection extends StatelessWidget {
  final String title;
  final Color color;
  final List<LiveMatch> matches;
  final Sport sport;
  final String emptyMessage;

  const _MatchSection({
    required this.title,
    required this.color,
    required this.matches,
    required this.sport,
    required this.emptyMessage,
  });

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${matches.length}',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (matches.isEmpty)
            EmptyStateBox(emptyMessage)
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 760 ? 2 : 1;
                final width = (constraints.maxWidth - (cols - 1) * 12) / cols;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final m in dedupeMatchCards(matches))
                      SizedBox(
                        key: ValueKey('live-card-${m.id}'),
                        width: width,
                        child: LiveScoreTile(
                          match: m,
                          sport: sport,
                          tournamentName: '',
                          onTap: () => openMatchScoreboard(context, m.id),
                        ),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}
