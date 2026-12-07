import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../theme/app_theme.dart';
import '../common.dart';

class RankingTab extends StatelessWidget {
  final List<RankingEntry> rankings;

  const RankingTab({super.key, required this.rankings});

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Ranking'),
          const SizedBox(height: 8),
          Text(
            'Current positions across sports1 ladders',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 20),
          if (rankings.isEmpty)
            const EmptyStateBox('No rankings yet')
          else
            for (final r in rankings) ...[
              _RankingCard(r),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

class _RankingCard extends StatelessWidget {
  final RankingEntry entry;

  const _RankingCard(this.entry);

  @override
  Widget build(BuildContext context) {
    final up = entry.movement > 0;
    final flat = entry.movement == 0;
    final moveColor = flat
        ? AppColors.textSecondary
        : (up ? AppColors.green : AppColors.red);
    final moveIcon = flat
        ? Icons.remove
        : (up ? Icons.arrow_drop_up : Icons.arrow_drop_down);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.navyFill,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '#${entry.position}',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.rankingName,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${entry.discipline.label} · ${entry.totalPlayers} players',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
                const SizedBox(height: 6),
                Text(
                  '${entry.points} pts',
                  style: TextStyle(
                    color: AppColors.indigo,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Column(
            children: [
              Icon(moveIcon, color: moveColor, size: 28),
              Text(
                flat ? '0' : '${entry.movement.abs()}',
                style: TextStyle(color: moveColor, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
