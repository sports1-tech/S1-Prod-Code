import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/share_link.dart';
import 'assign_court_dropdown.dart';
import 'common.dart';

/// Organizer panel: add / edit / remove umpires and open their dashboards.
class TournamentUmpiresPanel extends StatelessWidget {
  final Tournament tournament;

  const TournamentUmpiresPanel({super.key, required this.tournament});

  @override
  Widget build(BuildContext context) {
    final umpires = List<TournamentUmpire>.from(tournament.umpires)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return SoftCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.sports, color: AppColors.navy, size: 22),
              const SizedBox(width: 8),
              Text(
                'Umpires',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    children: [
                      OutlinedButton.icon(
                        onPressed: umpires.isEmpty
                            ? null
                            : () => _randomGenerate(context, tournament),
                        icon: const Icon(Icons.shuffle, size: 18),
                        label: const Text('Random generate'),
                      ),
                      FilledButton.icon(
                        onPressed: () => _addOrEdit(context, tournament),
                        icon: const Icon(Icons.person_add_alt_1, size: 18),
                        label: const Text('Add umpire'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Add umpires, then tap Random generate to allot upcoming matches '
            'to referees. Station an umpire on a court first if you want them '
            'to keep that court\'s fixtures.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          if (umpires.isEmpty)
            const EmptyStateBox(
              'No umpires yet. Tap Add umpire to build your roster.',
            )
          else
            for (final u in umpires) ...[
              _UmpireRow(tournament: tournament, umpire: u),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  static Future<void> _randomGenerate(
    BuildContext context,
    Tournament tournament,
  ) async {
    final upcoming = AppState.instance
        .matchesFor(tournament.id)
        .where(
          (m) =>
              m.status == LiveMatchStatus.upcoming &&
              m.teamA != 'BYE' &&
              m.teamB != 'BYE',
        )
        .length;
    if (upcoming == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No upcoming matches to allot. Generate fixtures first.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Randomly allot matches?'),
        content: Text(
          'This assigns $upcoming upcoming match${upcoming == 1 ? '' : 'es'} '
          'to your ${tournament.umpires.length} umpire'
          '${tournament.umpires.length == 1 ? '' : 's'} at random. '
          'Umpires already stationed on a court keep that court\'s fixtures. '
          'Live and finished matches are not changed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Random generate'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final msg = AppState.instance.randomAssignMatchUmpires(tournament.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg ?? 'Assignments updated'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  static Future<void> _addOrEdit(
    BuildContext context,
    Tournament tournament, {
    TournamentUmpire? existing,
  }) async {
    final controller = TextEditingController(text: existing?.name ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Add umpire' : 'Edit umpire'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Umpire name',
            hintText: 'e.g. Rahul Sharma',
          ),
          onSubmitted: (_) => Navigator.pop(ctx, true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(existing == null ? 'Add' : 'Save'),
          ),
        ],
      ),
    );
    if (saved != true || !context.mounted) return;
    final name = controller.text.trim();
    if (name.isEmpty) return;

    if (existing == null) {
      AppState.instance.addTournamentUmpire(tournament.id, name);
    } else {
      final err = AppState.instance.updateTournamentUmpire(
        tournament.id,
        existing.id,
        name,
      );
      if (err != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      }
    }
  }
}

class _UmpireRow extends StatelessWidget {
  final Tournament tournament;
  final TournamentUmpire umpire;

  const _UmpireRow({required this.tournament, required this.umpire});

  @override
  Widget build(BuildContext context) {
    final assigned = AppState.instance
        .matchesForUmpire(tournament.id, umpire.id)
        .length;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: AppColors.court.withValues(alpha: 0.15),
            child: Text(
              umpire.name.isEmpty ? '?' : umpire.name[0].toUpperCase(),
              style: TextStyle(
                color: AppColors.court,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  umpire.name,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (umpire.hasAssignedCourt)
                      CourtBadge(court: umpire.assignedCourt),
                    Text(
                      assigned == 0
                          ? (umpire.hasAssignedCourt
                              ? 'No matches on this court yet'
                              : 'No court assigned')
                          : '$assigned match${assigned == 1 ? '' : 'es'} assigned',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Open umpire profile',
            onPressed: () => context.push(
              '/tournament/${tournament.id}/umpire/${umpire.id}',
            ),
            icon: const Icon(Icons.dashboard_outlined, size: 20),
          ),
          IconButton(
            tooltip: 'Copy dashboard link',
            onPressed: () async {
              final url = ShareLink.umpireDashboard(tournament.id, umpire.id);
              await Clipboard.setData(ClipboardData(text: url));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Umpire dashboard link copied'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            icon: const Icon(Icons.link, size: 20),
          ),
          IconButton(
            tooltip: 'Edit',
            onPressed: () => TournamentUmpiresPanel._addOrEdit(
              context,
              tournament,
              existing: umpire,
            ),
            icon: const Icon(Icons.edit_outlined, size: 20),
          ),
          IconButton(
            tooltip: 'Remove',
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Remove umpire?'),
                  content: Text(
                    'Remove ${umpire.name}? They will be unassigned from all matches.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Remove'),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                AppState.instance.removeTournamentUmpire(
                  tournament.id,
                  umpire.id,
                );
              }
            },
            icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.red),
          ),
        ],
      ),
    );
  }
}

/// Dropdown to assign / clear an umpire (upcoming matches only).
class AssignUmpireDropdown extends StatelessWidget {
  final Tournament tournament;
  final LiveMatch match;
  final bool compact;

  const AssignUmpireDropdown({
    super.key,
    required this.tournament,
    required this.match,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final canEdit = match.status == LiveMatchStatus.upcoming;
    final umpires = List<TournamentUmpire>.from(tournament.umpires)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    if (!canEdit) {
      return Text(
        match.umpireDisplayLabel,
        style: TextStyle(
          color: match.hasUmpire ? AppColors.navy : AppColors.textSecondary,
          fontWeight: FontWeight.w600,
          fontSize: compact ? 12 : 13,
        ),
      );
    }

    if (umpires.isEmpty) {
      return Text(
        'Umpire Not Assigned — add umpires above first',
        style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
      );
    }

    return DropdownButtonFormField<String?>(
      value: match.umpireId,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: compact ? null : 'Assign umpire',
        hintText: 'Umpire Not Assigned',
        isDense: compact,
        contentPadding: EdgeInsets.symmetric(
          horizontal: 12,
          vertical: compact ? 8 : 12,
        ),
        border: const OutlineInputBorder(),
      ),
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('Umpire Not Assigned'),
        ),
        for (final u in umpires)
          DropdownMenuItem<String?>(
            value: u.id,
            child: Text(u.name),
          ),
      ],
      onChanged: (id) {
        final err = AppState.instance.assignMatchUmpire(match.id, umpireId: id);
        if (err != null && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(err)),
          );
        }
      },
    );
  }
}
