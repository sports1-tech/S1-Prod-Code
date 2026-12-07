import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../data/mock_data.dart';
import '../../models/models.dart';
import '../../theme/app_theme.dart';
import '../common.dart';

class OpponentsTab extends StatelessWidget {
  final List<OpponentRecord> opponents;

  const OpponentsTab({super.key, required this.opponents});

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Opponents'),
          const SizedBox(height: 8),
          Text(
            'Head-to-head records against players you have faced',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          if (opponents.isEmpty)
            const EmptyStateBox('No opponents yet')
          else
            for (final o in opponents) ...[
              _OpponentRow(o),
              const Divider(height: 1),
            ],
        ],
      ),
    );
  }
}

class _OpponentRow extends StatelessWidget {
  final OpponentRecord opponent;

  const _OpponentRow(this.opponent);

  @override
  Widget build(BuildContext context) {
    final total = opponent.wins + opponent.losses;
    final winRate = total == 0 ? 0.0 : opponent.wins / total;

    return InkWell(
      onTap: () {
        final id = opponent.playerId;
        if (id == null) return;
        final player = MockDb.playerById(id);
        if (player == null) return;
        context.go('/player/${player.id}/${player.slug}/info');
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            InitialsAvatar(
              initials: opponent.name
                  .split(' ')
                  .where((w) => w.isNotEmpty)
                  .take(2)
                  .map((w) => w[0])
                  .join()
                  .toUpperCase(),
              size: 44,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${opponent.countryFlag}  ${opponent.name}',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Last played ${Fmt.date(opponent.lastPlayed)}',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${opponent.wins}-${opponent.losses}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: AppColors.navy,
                  ),
                ),
                Text(
                  '${(winRate * 100).round()}% win',
                  style: TextStyle(
                    color: winRate >= 0.5 ? AppColors.green : AppColors.red,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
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
