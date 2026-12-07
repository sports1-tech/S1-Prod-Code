import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';
import '../widgets/common.dart';
import '../widgets/tournament_widgets.dart';
import '../widgets/user_avatar.dart';

/// Public path for an organiser's hosted history.
String hostProfileLocation(String organizerId) =>
    '/host/${Uri.encodeComponent(organizerId.trim())}';

/// Name and photo row. Opens the organiser history when an id is known.
class HostOrganiserTile extends StatelessWidget {
  final String organizerId;
  final String organizerName;

  const HostOrganiserTile({
    super.key,
    required this.organizerId,
    required this.organizerName,
  });

  @override
  Widget build(BuildContext context) {
    final name =
        organizerName.trim().isEmpty ? 'sports1' : organizerName.trim();
    final id = organizerId.trim();
    final me = AppState.instance.currentUser;
    final photo = me != null && me.id == id ? me.photoUrl : null;
    return Material(
      color: const Color(0xFFF4F3EF),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: id.isEmpty ? null : () => context.push(hostProfileLocation(id)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
          child: Row(
            children: [
              UserAvatar(
                  initials: _initials(name), photoUrl: photo, radius: 21),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      'Tournament organiser',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (id.isNotEmpty)
                Icon(Icons.chevron_right, color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class HostProfilePage extends StatelessWidget {
  final String organizerId;

  const HostProfilePage({super.key, required this.organizerId});

  @override
  Widget build(BuildContext context) {
    final id = Uri.decodeComponent(organizerId).trim();
    return AppScaffold(
      body: ListenableBuilder(
        listenable: AppState.instance,
        builder: (context, _) {
          final state = AppState.instance;
          final events = state.tournaments
              .where((t) =>
                  t.organizerId == id &&
                  t.sport == Sport.badminton &&
                  !t.isFriendly &&
                  t.status.isPublic)
              .toList();
          events.sort((a, b) {
            final byStatus = _rank(a.status).compareTo(_rank(b.status));
            if (byStatus != 0) return byStatus;
            return b.start.compareTo(a.start);
          });
          final name = events.isEmpty
              ? 'Organiser'
              : (events.first.organizerName.trim().isEmpty
                  ? 'Organiser'
                  : events.first.organizerName.trim());
          final me = state.currentUser;
          final photo = me != null && me.id == id ? me.photoUrl : null;
          final matches = <LiveMatch>[
            for (final t in events) ...state.matchesFor(t.id),
          ]..sort((a, b) => b.startTime.compareTo(a.startTime));
          final names = {for (final t in events) t.id: t.name};
          final live =
              events.where((t) => t.status == TournamentStatus.live).length;
          final completed = events
              .where((t) => t.status == TournamentStatus.completed)
              .length;
          final upcoming =
              events.where((t) => t.status == TournamentStatus.upcoming).length;

          return PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    UserAvatar(
                      initials: _initials(name),
                      photoUrl: photo,
                      radius: 28,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Badminton organiser on sports1',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'Overview',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _Stat(
                      label: 'Tournaments hosted',
                      value: '${events.length}',
                    ),
                    _Stat(
                      label: 'Matches hosted',
                      value: '${matches.length}',
                    ),
                    _Stat(label: 'Upcoming', value: '$upcoming'),
                    _Stat(label: 'Live now', value: '$live'),
                    _Stat(label: 'Completed', value: '$completed'),
                  ],
                ),
                const SizedBox(height: 22),
                Text(
                  'Tournaments hosted',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 10),
                if (events.isEmpty)
                  const EmptyStateBox(
                    'This organiser has no public badminton tournaments yet.',
                  )
                else
                  for (final t in events) ...[
                    _EventRow(
                        tournament: t, matches: state.matchesFor(t.id).length),
                    const SizedBox(height: 10),
                  ],
                const SizedBox(height: 12),
                Text(
                  'Matches hosted',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  matches.isEmpty
                      ? 'Fixtures show up here after a draw is published.'
                      : '${matches.length} matches across these tournaments.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 10),
                if (matches.isNotEmpty)
                  for (final match in matches.take(30)) ...[
                    _MatchRow(
                      match: match,
                      tournamentName: names[match.tournamentId] ?? '',
                    ),
                    const SizedBox(height: 8),
                  ],
                if (matches.length > 30)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '${matches.length - 30} older matches are not listed.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                const SizedBox(height: 28),
              ],
            ),
          );
        },
      ),
    );
  }

  int _rank(TournamentStatus status) => switch (status) {
        TournamentStatus.live => 0,
        TournamentStatus.upcoming => 1,
        TournamentStatus.completed => 2,
        TournamentStatus.draft => 3,
      };
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;

  const _Stat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 160,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w800,
              fontSize: 22,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  final Tournament tournament;
  final int matches;

  const _EventRow({required this.tournament, required this.matches});

  @override
  Widget build(BuildContext context) {
    final t = tournament;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => context.push('/tournament/${t.id}'),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.divider),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${t.format.label} · ${Fmt.range(t.start, t.end)} · '
                      '${matches == 1 ? '1 match' : '$matches matches'}',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(t.status),
            ],
          ),
        ),
      ),
    );
  }
}

class _MatchRow extends StatelessWidget {
  final LiveMatch match;
  final String tournamentName;

  const _MatchRow({required this.match, required this.tournamentName});

  @override
  Widget build(BuildContext context) {
    final label = switch (match.status) {
      LiveMatchStatus.live => 'Live',
      LiveMatchStatus.finished => 'Finished',
      LiveMatchStatus.upcoming => 'Upcoming',
    };
    final color = switch (match.status) {
      LiveMatchStatus.live => AppColors.live,
      LiveMatchStatus.finished => AppColors.textSecondary,
      LiveMatchStatus.upcoming => AppColors.blue,
    };
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => context.push('/match/${match.id}'),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.divider),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${match.teamA} vs ${match.teamB}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (tournamentName.isNotEmpty) tournamentName,
                        if (match.round.trim().isNotEmpty) match.round,
                        match.category.shortLabel,
                        Fmt.date(match.startTime),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _initials(String name) {
  final words = name.split(' ').where((w) => w.isNotEmpty).take(2).toList();
  if (words.isEmpty) return 'S1';
  return words.map((w) => w[0]).join().toUpperCase();
}
