import 'package:flutter/material.dart';

import '../models/registration_kyc.dart';
import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Confirmed players grouped by category, with present / absent controls.
class OrganizerAttendanceList extends StatelessWidget {
  final List<Tournament> tournaments;
  final List<Registration> registrations;
  final String? selectedTournamentId;

  const OrganizerAttendanceList({
    super.key,
    required this.tournaments,
    required this.registrations,
    required this.selectedTournamentId,
  });

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < 600;
    Tournament? tournament;
    if (selectedTournamentId != null) {
      for (final t in tournaments) {
        if (t.id == selectedTournamentId) {
          tournament = t;
          break;
        }
      }
    }

    return SoftCard(
      padding: phone
          ? const EdgeInsets.fromLTRB(14, 16, 14, 12)
          : const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Attendance List',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            'Mark present (✓) or absent (✗) on tournament day. Present applies '
            'to every category the player entered. Absent emails them to report.',
            style: TextStyle(color: AppColors.textSecondary, height: 1.4),
          ),
          const SizedBox(height: 16),
          if (tournament == null)
            Text(
              'Choose a tournament above to mark attendance.',
              style: TextStyle(color: AppColors.textSecondary),
            )
          else
            _AttendanceBody(
              tournament: tournament,
              registrations: [
                for (final r in registrations)
                  if (r.tournamentId == tournament.id && r.isConfirmed) r,
              ],
            ),
        ],
      ),
    );
  }
}

class _AttendanceBody extends StatefulWidget {
  final Tournament tournament;
  final List<Registration> registrations;

  const _AttendanceBody({
    required this.tournament,
    required this.registrations,
  });

  @override
  State<_AttendanceBody> createState() => _AttendanceBodyState();
}

class _AttendanceBodyState extends State<_AttendanceBody> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.registrations.isEmpty) {
      return const EmptyStateBox(
        'No confirmed players yet. Attendance opens once entries are confirmed.',
      );
    }

    final byCategory = <LeaderboardCategory, List<_PlayerRow>>{};
    final players = <String, _PlayerRow>{};
    for (final r in widget.registrations) {
      final row = players.putIfAbsent(
        r.userId,
        () => _PlayerRow(
          userId: r.userId,
          name: r.playerName.trim().isEmpty ? 'Player' : r.playerName.trim(),
          attendance: r.attendance,
          categories: [],
        ),
      );
      row.categories.add(r.category);
      row.attendance ??= r.attendance;
      if (r.attendance != null) row.attendance = r.attendance;
    }

    final needle = _query.trim().toLowerCase();
    final visiblePlayers = players.values.where((p) {
      if (needle.isEmpty) return true;
      if (p.name.toLowerCase().contains(needle)) return true;
      for (final c in p.categories) {
        if (c.label.toLowerCase().contains(needle) ||
            c.shortLabel.toLowerCase().contains(needle)) {
          return true;
        }
        final doubles = AppState.instance
            .registrationFor(
              widget.tournament.id,
              p.userId,
              category: c,
            )
            ?.displayName
            .toLowerCase();
        if (doubles != null && doubles.contains(needle)) return true;
      }
      return false;
    }).toList();

    for (final player in visiblePlayers) {
      player.categories.sort((a, b) => a.label.compareTo(b.label));
      for (final c in player.categories) {
        byCategory.putIfAbsent(c, () => []).add(player);
      }
    }
    final categories = byCategory.keys.toList()
      ..sort((a, b) => a.label.compareTo(b.label));

    final presentCount = players.values
        .where((p) => p.attendance == AttendanceStatus.present)
        .length;
    final absentCount = players.values
        .where((p) => p.attendance == AttendanceStatus.absent)
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _search,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search player or category…',
            prefixIcon: const Icon(Icons.search, color: Colors.black87),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    onPressed: () {
                      _search.clear();
                      setState(() => _query = '');
                    },
                    icon: const Icon(Icons.clear, color: Colors.black54),
                  ),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.black, width: 1.4),
            ),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
          ),
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: 10),
        Text(
          '${players.length} players · $presentCount present · $absentCount absent'
          '${needle.isEmpty ? '' : ' · ${visiblePlayers.length} match'}',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        if (categories.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              'No players match “${_query.trim()}”.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          )
        else
          for (final category in categories) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 8),
              child: Text(
                category.label,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: AppColors.navy,
                ),
              ),
            ),
            for (final player in byCategory[category]!)
              _AttendanceTile(
                tournamentId: widget.tournament.id,
                player: player,
                category: category,
              ),
            const SizedBox(height: 4),
          ],
      ],
    );
  }
}

class _PlayerRow {
  final String userId;
  final String name;
  AttendanceStatus? attendance;
  final List<LeaderboardCategory> categories;

  _PlayerRow({
    required this.userId,
    required this.name,
    required this.attendance,
    required this.categories,
  });
}

class _AttendanceTile extends StatefulWidget {
  final String tournamentId;
  final _PlayerRow player;
  final LeaderboardCategory category;

  const _AttendanceTile({
    required this.tournamentId,
    required this.player,
    required this.category,
  });

  @override
  State<_AttendanceTile> createState() => _AttendanceTileState();
}

class _AttendanceTileState extends State<_AttendanceTile> {
  bool _busy = false;

  Future<void> _mark(AttendanceStatus status) async {
    if (_busy) return;
    setState(() => _busy = true);
    final error = await AppState.instance.setPlayerAttendance(
      tournamentId: widget.tournamentId,
      userId: widget.player.userId,
      status: status,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    final messenger = ScaffoldMessenger.of(context);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          status == AttendanceStatus.present
              ? '${widget.player.name} marked present in all their categories.'
              : '${widget.player.name} marked absent — email on the way.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final present = player.attendance == AttendanceStatus.present;
    final absent = player.attendance == AttendanceStatus.absent;
    final doublesLabel = widget.category.isDoubles
        ? AppState.instance
            .registrationFor(
              widget.tournamentId,
              player.userId,
              category: widget.category,
            )
            ?.displayName
        : null;
    final label = doublesLabel ?? player.name;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
                if (player.categories.length > 1) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Also in ${player.categories.where((c) => c != widget.category).map((c) => c.shortLabel).join(', ')}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          _MarkButton(
            tooltip: 'Mark present',
            label: '✓',
            selected: present,
            selectedColor: const Color(0xFF15803D),
            busy: _busy,
            onTap: () => _mark(AttendanceStatus.present),
          ),
          const SizedBox(width: 6),
          _MarkButton(
            tooltip: 'Mark absent',
            label: '✗',
            selected: absent,
            selectedColor: const Color(0xFFB91C1C),
            busy: _busy,
            onTap: () => _mark(AttendanceStatus.absent),
          ),
        ],
      ),
    );
  }
}

class _MarkButton extends StatelessWidget {
  final String tooltip;
  final String label;
  final bool selected;
  final Color selectedColor;
  final bool busy;
  final VoidCallback onTap;

  const _MarkButton({
    required this.tooltip,
    required this.label,
    required this.selected,
    required this.selectedColor,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: selected ? selectedColor : Colors.white,
        shape: CircleBorder(
          side: BorderSide(
            color: selected ? selectedColor : const Color(0xFF9CA3AF),
            width: 1.5,
          ),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: busy ? null : onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: busy
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: selected ? Colors.white : selectedColor,
                      ),
                    )
                  // Unicode glyphs stay visible even when Material Icons are
                  // tree-shaken out of the Flutter web build.
                  : Text(
                      label,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        height: 1,
                        color: selected ? Colors.white : selectedColor,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
