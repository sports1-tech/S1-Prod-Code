import 'dart:async';

import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/tournament_finish_estimator.dart';
import 'common.dart';

/// Public Overview card: estimated tournament finish from timed match history.
class TournamentFinishEstimatorCard extends StatefulWidget {
  final Tournament tournament;

  const TournamentFinishEstimatorCard({super.key, required this.tournament});

  @override
  State<TournamentFinishEstimatorCard> createState() =>
      _TournamentFinishEstimatorCardState();
}

class _TournamentFinishEstimatorCardState
    extends State<TournamentFinishEstimatorCard> {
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
    final t = widget.tournament;
    final matches = AppState.instance.matchesFor(t.id);
    final estimate = TournamentFinishEstimator.estimate(
      t,
      matches,
      now: DateTime.now().toUtc(),
    );

    return SoftCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.court.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.schedule_outlined,
                  color: AppColors.court,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Finish estimator',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: AppColors.navy,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (estimate.tournamentComplete) ...[
            Text(
              estimate.estimatedFinishAt != null
                  ? 'Tournament finished · ${estimate.finishIstLabel()}'
                  : 'Tournament finished',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 20,
                color: AppColors.navy,
                height: 1.25,
              ),
            ),
            if (estimate.sampleCount > 0) ...[
              const SizedBox(height: 8),
              Text(
                'Average match length ${estimate.averageMatchLabel} '
                '(${estimate.sampleCount} timed '
                '${estimate.sampleCount == 1 ? 'match' : 'matches'}).',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  height: 1.4,
                  fontSize: 13,
                ),
              ),
            ],
          ] else if (!estimate.hasEstimate) ...[
            Text(
              estimate.unavailableReason ??
                  'Finish time not available yet.',
              style: TextStyle(
                color: AppColors.textSecondary,
                height: 1.45,
                fontSize: 14,
              ),
            ),
            if (estimate.remainingMatches > 0) ...[
              const SizedBox(height: 10),
              Text(
                _progressLine(estimate),
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ] else ...[
            Text(
              'Est. finish · ${estimate.finishIstLabel()}',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 22,
                color: AppColors.navy,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'About ${estimate.remainingLabel()} remaining',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: AppColors.court,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Based on ${estimate.sampleCount} finished '
              '${estimate.sampleCount == 1 ? 'match' : 'matches'} '
              '(avg ${estimate.averageMatchLabel}) · '
              '${estimate.parallelCourts} '
              '${estimate.parallelCourts == 1 ? 'court' : 'courts'} · '
              '${estimate.remainingMatches} left',
              style: TextStyle(
                color: AppColors.textSecondary,
                height: 1.4,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 12),
            _MatchProgressBar(estimate: estimate),
          ],
        ],
      ),
    );
  }

  String _progressLine(TournamentFinishEstimate e) {
    final parts = <String>[];
    if (e.finishedCount > 0) parts.add('${e.finishedCount} done');
    if (e.liveCount > 0) parts.add('${e.liveCount} live');
    if (e.upcomingCount > 0) parts.add('${e.upcomingCount} upcoming');
    return parts.join(' · ');
  }
}

class _MatchProgressBar extends StatelessWidget {
  final TournamentFinishEstimate estimate;

  const _MatchProgressBar({required this.estimate});

  @override
  Widget build(BuildContext context) {
    final total = estimate.finishedCount + estimate.remainingMatches;
    if (total <= 0) return const SizedBox.shrink();
    final done = estimate.finishedCount / total;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: done.clamp(0.0, 1.0),
            minHeight: 8,
            backgroundColor: AppColors.surfaceMuted,
            color: AppColors.court,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${estimate.finishedCount} of $total matches finished',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
