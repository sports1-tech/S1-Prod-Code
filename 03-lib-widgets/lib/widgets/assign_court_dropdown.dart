import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Assign this match to one of the tournament's courts.
class AssignCourtDropdown extends StatelessWidget {
  final Tournament tournament;
  final LiveMatch match;

  const AssignCourtDropdown({
    super.key,
    required this.tournament,
    required this.match,
  });

  @override
  Widget build(BuildContext context) {
    final labels =
        tournament.isCricket ? tournament.pitchLabels : tournament.courtLabels;
    final current = match.court.trim();
    // Legacy courts outside the hosted count are treated as unassigned.
    final value =
        current.isNotEmpty && labels.contains(current) ? current : null;

    return DropdownButtonFormField<String?>(
      value: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: tournament.isCricket ? 'Pitch' : 'Court',
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(),
      ),
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('Unassigned'),
        ),
        for (final c in labels)
          DropdownMenuItem<String?>(
            value: c,
            child: Text(c),
          ),
      ],
      onChanged: (court) {
        final err = AppState.instance.assignMatchCourt(match.id, court);
        if (err != null && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(err)),
          );
        }
      },
    );
  }
}

/// Chip used when a court name is shown as a badge.
class CourtBadge extends StatelessWidget {
  final String court;

  const CourtBadge({super.key, required this.court});

  @override
  Widget build(BuildContext context) {
    if (court.trim().isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.court.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.court.withValues(alpha: 0.28)),
      ),
      child: Text(
        court.trim(),
        style: TextStyle(
          color: AppColors.courtDark,
          fontWeight: FontWeight.w800,
          fontSize: 11,
        ),
      ),
    );
  }
}
