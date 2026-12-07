import 'package:flutter/material.dart';
import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/common.dart';
import '../widgets/tournament_share_gate.dart';
import '../widgets/tournament_widgets.dart';

/// Dashboard for a single umpire — only matches assigned to them.
class UmpireDashboardPage extends StatelessWidget {
  final String tournamentId;
  final String umpireId;

  const UmpireDashboardPage({
    super.key,
    required this.tournamentId,
    required this.umpireId,
  });

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      body: TournamentShareGate(
        tournamentId: tournamentId,
        builder: (context, t) {
          final state = AppState.instance;
          final umpire = state.umpireById(tournamentId, umpireId);
          if (umpire == null) {
            return PageWidth(
              child: EmptyStateBox(
                'Umpire not found for ${t.name}. Ask the organizer to share a fresh link.',
              ),
            );
          }
          final ump = umpire;

          final matches = state.matchesForUmpire(tournamentId, umpireId);
          final live =
              matches.where((m) => m.status == LiveMatchStatus.live).length;
          final upcoming =
              matches.where((m) => m.status == LiveMatchStatus.upcoming).length;

          return PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SoftCard(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          IconButton(
                            constraints:
                                const BoxConstraints(minWidth: 48, minHeight: 48),
                            onPressed: () => AppBackButton.goBack(
                              context,
                              fallback: '/tournament/$tournamentId',
                            ),
                            icon: const Icon(Icons.arrow_back),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Umpire profile',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(
                                        color: AppColors.textSecondary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                Text(
                                  ump.name,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(
                                        color: AppColors.navy,
                                        fontWeight: FontWeight.w900,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        t.name,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${matches.length} assigned · $live live · $upcoming upcoming',
                        style: TextStyle(
                          color: AppColors.court,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 16),
                      _UmpireCourtAssignment(
                        tournament: t,
                        umpire: ump,
                        canEdit: state.currentUser?.id == t.organizerId,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Your matches',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 10),
                if (matches.isEmpty)
                  EmptyStateBox(
                    ump.hasAssignedCourt
                        ? 'No matches on ${ump.assignedCourt} yet. Assign fixtures to that court, or pick another court above.'
                        : 'No matches assigned yet. Pick a court above to take upcoming matches on that court.',
                  )
                else
                  for (final m in matches) ...[
                    SoftCard(
                      padding: const EdgeInsets.all(14),
                      child: LiveScoreTile(
                        match: m,
                        sport: t.sport,
                        tournamentName: t.name,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                const SizedBox(height: 24),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _UmpireCourtAssignment extends StatelessWidget {
  final Tournament tournament;
  final TournamentUmpire umpire;
  final bool canEdit;

  const _UmpireCourtAssignment({
    required this.tournament,
    required this.umpire,
    required this.canEdit,
  });

  @override
  Widget build(BuildContext context) {
    final labels = tournament.courtLabels;
    final current = umpire.assignedCourt.trim();
    final value =
        current.isEmpty ? null : (labels.contains(current) ? current : current);

    if (!canEdit) {
      return Row(
        children: [
          Icon(Icons.place_outlined, size: 18, color: AppColors.court),
          const SizedBox(width: 8),
          Text(
            umpire.hasAssignedCourt
                ? 'Stationed on ${umpire.assignedCourt}'
                : 'No court assigned yet',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: umpire.hasAssignedCourt
                  ? AppColors.navy
                  : AppColors.textSecondary,
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Assigned court',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: AppColors.navy,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Station this umpire on one court. Upcoming matches on that court are assigned to them.',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12.5,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String?>(
          value: value,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Court',
            hintText: 'Not assigned',
            border: OutlineInputBorder(),
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Not assigned'),
            ),
            for (final c in labels)
              DropdownMenuItem<String?>(
                value: c,
                child: Text(c),
              ),
            if (current.isNotEmpty && !labels.contains(current))
              DropdownMenuItem<String?>(
                value: current,
                child: Text(current),
              ),
          ],
          onChanged: (court) {
            final msg = AppState.instance.setUmpireAssignedCourt(
              tournamentId: tournament.id,
              umpireId: umpire.id,
              court: court,
            );
            if (msg != null && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(msg),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
          },
        ),
      ],
    );
  }
}
