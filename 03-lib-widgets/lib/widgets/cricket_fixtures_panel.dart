import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/open_match.dart';

/// Generate and review cricket fixtures by category.
class CricketFixturesPanel extends StatelessWidget {
  final String tournamentId;

  const CricketFixturesPanel({super.key, required this.tournamentId});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final t = AppState.instance.tournamentById(tournamentId);
        if (t == null || !t.isCricket) {
          return const Text('Not a cricket tournament');
        }
        final cfg = t.cricket ?? CricketTournamentConfig();
        final matches = AppState.instance.matchesFor(tournamentId);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Fixtures',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              'Build the schedule from registered teams. Live scoring opens from each match.',
              style: TextStyle(color: AppColors.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final cat in cfg.categories)
                  FilledButton.tonal(
                    onPressed: () {
                      final err = AppState.instance.generateCricketFixtures(
                        tournamentId,
                        cat,
                        replace: matches.any(
                          (m) => m.cricket?.category == cat,
                        ),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            err ?? 'Fixtures ready for ${cat.label}',
                          ),
                        ),
                      );
                    },
                    child: Text('Generate · ${cat.label}'),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            if (matches.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'No fixtures yet. Add teams, then generate a category.',
                ),
              )
            else
              for (final m in matches)
                _FixtureTile(match: m),
          ],
        );
      },
    );
  }
}

class _FixtureTile extends StatelessWidget {
  final LiveMatch match;
  const _FixtureTile({required this.match});

  @override
  Widget build(BuildContext context) {
    final live = match.status == LiveMatchStatus.live;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: AppColors.divider),
      ),
      child: ListTile(
        onTap: () => openMatchScoreboard(context, match.id),
        title: Text(
          '${match.teamA} vs ${match.teamB}',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          [
            match.round,
            if (match.court.isNotEmpty) match.court,
            if (match.cricket?.category != null)
              match.cricket!.category!.label,
            switch (match.status) {
              LiveMatchStatus.live => 'LIVE',
              LiveMatchStatus.upcoming => 'Upcoming',
              LiveMatchStatus.finished => 'Finished',
            },
          ].where((s) => s.trim().isNotEmpty).join(' · '),
        ),
        trailing: live
            ? const Chip(
                label: Text('LIVE'),
                backgroundColor: AppColors.live,
                labelStyle: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                ),
              )
            : const Icon(Icons.chevron_right),
      ),
    );
  }
}
