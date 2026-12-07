import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../services/analytics_service.dart';
import '../theme/app_theme.dart';
import '../utils/open_match.dart';
import '../utils/seed_labels.dart';
import 'common.dart';
import 'live_ui.dart';
import 'match_play_timer.dart';
import 'venue_maps_link.dart';

class StatusBadge extends StatelessWidget {
  final TournamentStatus status;

  const StatusBadge(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    if (status == TournamentStatus.live) {
      return const LiveBadge(label: 'Live Now', fontSize: 12);
    }
    final color = switch (status) {
      TournamentStatus.live => AppColors.live,
      TournamentStatus.upcoming => AppColors.blue,
      TournamentStatus.draft => AppColors.orange,
      TournamentStatus.completed => AppColors.textSecondary,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            status.label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class TournamentCard extends StatelessWidget {
  final Tournament tournament;
  final int registered;

  const TournamentCard({
    super.key,
    required this.tournament,
    required this.registered,
  });

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        unawaited(AnalyticsService.instance.logTournamentBannerClick(
          tournamentId: t.id,
          tournamentName: t.name,
          source: 'tournament_card',
        ));
        context.go('/tournament/${t.id}');
      },
      child: SoftCard(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.navyFill.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(t.sport.icon, color: AppColors.navy),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.sport.label.toUpperCase(),
                        style: TextStyle(
                          color: AppColors.indigo,
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        t.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.navy,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusBadge(t.status),
              ],
            ),
            const SizedBox(height: 14),
            VenueMapsLink(
              location: t.location,
              mapsUrl: t.mapsUrl,
              compact: true,
            ),
            const SizedBox(height: 6),
            _InfoRow(Icons.calendar_today_outlined, Fmt.range(t.start, t.end)),
            const SizedBox(height: 6),
            _InfoRow(
              Icons.group_outlined,
              '$registered / ${t.maxParticipants} registered · ${t.entryFeeLabel}',
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  t.format.label,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  'View details ›',
                  style: TextStyle(
                    color: AppColors.blue,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoRow(this.icon, this.text);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: AppColors.textSecondary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style:
                TextStyle(color: AppColors.textSecondary, fontSize: 13),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// Score row used in live scores page and tournament detail.
///
/// Shows **set wins** (1–1, 2–1) and **current game points** so spectators
/// can follow a match the way a courtside board does. Both update from
/// [AppState] as the organizer taps.
class LiveScoreTile extends StatelessWidget {
  final LiveMatch match;
  final Sport sport;
  final String tournamentName;
  final VoidCallback? onTap;

  const LiveScoreTile({
    super.key,
    required this.match,
    required this.sport,
    required this.tournamentName,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final m = match;
    final live = m.status == LiveMatchStatus.live;
    final finished = m.status == LiveMatchStatus.finished;
    final open = onTap ?? () => openMatchScoreboard(context, m.id);
    final sets = m.setScoresForDisplay;
    final currentSet =
        live ? m.currentSetNumber : (sets.isEmpty ? 1 : sets.length);

    return InkWell(
      key: ValueKey(
        'match-tile-${m.id}-${m.liveSetsA}-${m.liveSetsB}-${m.scoreA}-${m.scoreB}-${m.periods.length}',
      ),
      borderRadius: BorderRadius.circular(12),
      onTap: open,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color:
                live ? AppColors.red.withValues(alpha: 0.4) : AppColors.divider,
            width: live ? 1.4 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(sport.icon, size: 15, color: AppColors.indigo),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    [
                      if (tournamentName.trim().isNotEmpty) tournamentName,
                      if (m.venueName().isNotEmpty) m.venueName(),
                      if (m.court.isNotEmpty) m.court,
                      m.round,
                    ].where((s) => s.trim().isNotEmpty).join(' · '),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (live)
                  const StatusBadge(TournamentStatus.live)
                else
                  Text(
                    finished ? 'Final' : Fmt.dateTime(m.startTime),
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              m.umpireDisplayLabel,
              style: TextStyle(
                color: m.hasUmpire ? AppColors.court : AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (m.venueName().isNotEmpty) ...[
              const SizedBox(height: 6),
              VenueMapsLink(
                location: m.venueDetails.trim().isNotEmpty
                    ? '${m.venueName()}, ${m.venueDetails.trim()}'
                    : m.venueName(),
                mapsUrl: m.resolvedMapsUrl(),
                compact: true,
              ),
            ],
            const SizedBox(height: 12),
            if (sport == Sport.cricket || m.isCricketMatch) ...[
              Text(
                '${m.teamA} vs ${m.teamB}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                m.cricket == null
                    ? 'Yet to start'
                    : LiveUi.cricketScoreLine(m),
                style: TextStyle(
                  color: live ? AppColors.red : AppColors.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ] else ...[
              Row(
                children: [
                  const Spacer(),
                  _ScoreColHead(label: 'SETS', hint: 'Match'),
                  const SizedBox(width: 10),
                  _ScoreColHead(
                    label: live ? 'GAME $currentSet' : 'PTS',
                    hint: live ? 'This set' : 'Last',
                    accent: live,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _LiveScorePlayerRow(
                names: _sideNames(m, m.teamA),
                sets: m.liveSetsA,
                points: live
                    ? m.scoreA
                    : finished
                        ? (m.periods.isNotEmpty ? m.periods.last.$1 : m.scoreA)
                        : null,
                leading: finished && _aWon(m),
                live: live,
              ),
              const SizedBox(height: 6),
              _LiveScorePlayerRow(
                names: _sideNames(m, m.teamB),
                sets: m.liveSetsB,
                points: live
                    ? m.scoreB
                    : finished
                        ? (m.periods.isNotEmpty ? m.periods.last.$2 : m.scoreB)
                        : null,
                leading: finished && !_aWon(m),
                live: live,
              ),
              if (sets.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < sets.length; i++)
                      _SetChip(
                        label: 'G${i + 1}  ${sets[i].$1}–${sets[i].$2}',
                        current: live && i == sets.length - 1,
                      ),
                  ],
                ),
              ],
              if (m.periodLabel.isNotEmpty && (live || finished)) ...[
                const SizedBox(height: 8),
                Text(
                  live
                      ? 'Sets ${m.liveSetsA}–${m.liveSetsB}  ·  ${m.periodLabel}'
                      : m.periodLabel,
                  style: TextStyle(
                    color: live ? AppColors.red : AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
            if (m.playedStartedAt != null) ...[
              const SizedBox(height: 8),
              MatchPlayTimerText(
                match: m,
                showSets: (live || finished) &&
                    sport != Sport.cricket &&
                    !m.isCricketMatch,
              ),
            ],
          ],
        ),
      ),
    );
  }

  static List<String> _sideNames(LiveMatch m, String side) {
    final names = LiveMatch.displayNamesOnSide(side);
    if (names.isEmpty) return [SeedLabels.labeledMatchSide(m, side)];
    final labeled = SeedLabels.labeledMatchSide(m, side);
    if (names.length == 1) return [labeled];
    final seed = SeedLabels.seedForName(m.tournamentId, m.category, side);
    return [
      SeedLabels.format(names.first, seed),
      ...names.skip(1),
    ];
  }

  static bool _aWon(LiveMatch m) {
    var a = 0;
    var b = 0;
    for (final p in m.periods) {
      if (p.$1 > p.$2) a++;
      if (p.$2 > p.$1) b++;
    }
    return a >= b;
  }
}

class _ScoreColHead extends StatelessWidget {
  final String label;
  final String hint;
  final bool accent;

  const _ScoreColHead({
    required this.label,
    required this.hint,
    this.accent = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = accent ? AppColors.live : AppColors.textSecondary;
    return SizedBox(
      width: 56,
      child: Column(
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w900,
              fontSize: 11,
              letterSpacing: 0.4,
            ),
          ),
          Text(
            hint,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: color.withValues(alpha: 0.8),
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveScorePlayerRow extends StatelessWidget {
  final List<String> names;
  final int sets;
  final int? points;
  final bool leading;
  final bool live;

  const _LiveScorePlayerRow({
    required this.names,
    required this.sets,
    required this.points,
    required this.leading,
    required this.live,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final name in names)
                Text(
                  name,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: leading ? FontWeight.w800 : FontWeight.w600,
                    color: AppColors.textPrimary,
                    fontSize: names.length > 1 ? 13.5 : 15,
                    height: 1.2,
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          width: 56,
          child: Text(
            '$sets',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              color: AppColors.navy,
              fontSize: 22,
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 56,
          child: Text(
            points == null ? '–' : '$points',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              color: live ? AppColors.live : AppColors.navy,
              fontSize: 22,
            ),
          ),
        ),
      ],
    );
  }
}

class _SetChip extends StatelessWidget {
  final String label;
  final bool current;

  const _SetChip({required this.label, required this.current});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: current
            ? AppColors.live.withValues(alpha: 0.12)
            : AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: current
              ? AppColors.live.withValues(alpha: 0.35)
              : AppColors.divider,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: current ? AppColors.live : AppColors.textSecondary,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    );
  }
}

/// Home / Live Tournaments list: one card per live (or scoring) tournament.
class LiveTournamentCard extends StatelessWidget {
  final Tournament tournament;
  final int liveCount;
  final int upcomingCount;
  final VoidCallback? onTap;

  const LiveTournamentCard({
    super.key,
    required this.tournament,
    required this.liveCount,
    this.upcomingCount = 0,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.live.withValues(alpha: 0.35)),
          boxShadow: [
            BoxShadow(
              color: AppColors.live.withValues(alpha: 0.06),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.live.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(t.sport.icon, color: AppColors.live),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (t.location.trim().isNotEmpty) t.location,
                      if (liveCount > 0) '$liveCount live',
                      if (upcomingCount > 0) '$upcomingCount upcoming',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const StatusBadge(TournamentStatus.live),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, color: AppColors.textSecondary),
          ],
        ),
      ),
    );
  }
}
