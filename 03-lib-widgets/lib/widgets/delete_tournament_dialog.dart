import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';

/// Asks the organizer to confirm, then deletes [tournament] if they host it.
/// Returns true when the tournament was removed.
Future<bool> confirmAndDeleteTournament(
  BuildContext context,
  Tournament tournament, {
  bool leaveManagePage = false,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        title: const Text('Delete tournament?'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '“${tournament.name}” will be removed from Sports1 for everyone.',
                style: const TextStyle(height: 1.4),
              ),
              const SizedBox(height: 12),
              Text(
                'Registrations, matches, draws and messages for this event are deleted too. This cannot be undone.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  height: 1.4,
                  fontSize: 13.5,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.live,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete permanently'),
          ),
        ],
      );
    },
  );
  if (confirmed != true || !context.mounted) return false;

  final err = await AppState.instance.deleteTournament(tournament.id);
  if (!context.mounted) return false;
  if (err != null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(err),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return false;
  }

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('“${tournament.name}” deleted'),
      behavior: SnackBarBehavior.floating,
    ),
  );
  if (leaveManagePage) {
    context.go('/organizer');
  }
  return true;
}
