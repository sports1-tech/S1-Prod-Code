import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../theme/app_theme.dart';
import '../common.dart';

class EventsTab extends StatelessWidget {
  final List<EventEntry> events;

  const EventsTab({super.key, required this.events});

  @override
  Widget build(BuildContext context) {
    final upcoming = events.where((e) => !e.finished).toList();
    final past = events.where((e) => e.finished).toList();

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Events'),
          const SizedBox(height: 16),
          Text(
            'Active & upcoming',
            style: TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 10),
          if (upcoming.isEmpty)
            const EmptyStateBox('No upcoming events')
          else
            for (final e in upcoming) ...[
              _EventCard(e),
              const SizedBox(height: 10),
            ],
          const SizedBox(height: 16),
          Text(
            'Past events',
            style: TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 10),
          if (past.isEmpty)
            const EmptyStateBox('No past events')
          else
            for (final e in past) ...[
              _EventCard(e),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  final EventEntry event;

  const _EventCard(this.event);

  @override
  Widget build(BuildContext context) {
    final typeLabel = event.type == EventType.tournament ? 'Tournament' : 'League';
    final accent = event.finished ? AppColors.indigo : AppColors.green;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
        color: AppColors.surface,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              event.type == EventType.tournament
                  ? Icons.emoji_events_outlined
                  : Icons.groups_outlined,
              color: accent,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.name,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$typeLabel · ${Fmt.range(event.start, event.end)}',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
                Text(
                  event.location,
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 8),
                Text(
                  event.result,
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
