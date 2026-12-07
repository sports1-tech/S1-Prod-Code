import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'player_match_search_field.dart';

/// Organizer: choose random vs seeded draw and assign Seed 1, 2, 3…
class TournamentSeedingPanel extends StatefulWidget {
  final Tournament tournament;
  final LeaderboardCategory category;
  final ValueChanged<LeaderboardCategory>? onCategoryChanged;

  const TournamentSeedingPanel({
    super.key,
    required this.tournament,
    required this.category,
    this.onCategoryChanged,
  });

  @override
  State<TournamentSeedingPanel> createState() => _TournamentSeedingPanelState();
}

class _TournamentSeedingPanelState extends State<TournamentSeedingPanel> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Registration r) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (r.displayName.toLowerCase().contains(q)) return true;
    if (r.playerName.toLowerCase().contains(q)) return true;
    if ((r.partnerName ?? '').toLowerCase().contains(q)) return true;
    if (r.seed != null && 'seed ${r.seed}'.contains(q)) return true;
    return false;
  }

  List<Registration> _sortedEntrants(List<Registration> entrants) {
    final list = List<Registration>.from(entrants);
    list.sort((a, b) {
      final as = a.seed;
      final bs = b.seed;
      if (as != null && bs != null) return as.compareTo(bs);
      if (as != null) return -1;
      if (bs != null) return 1;
      return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final tournament = widget.tournament;
    final category = widget.category;
    final state = AppState.instance;
    final entrants = state.confirmedRegistrationsForCategory(
      tournament.id,
      category,
    );
    final locked = state.isSeedingLocked(tournament.id, category);
    final seededCount = entrants.where((r) => r.seed != null).length;
    final shown = _sortedEntrants(entrants.where(_matches).toList());

    return SoftCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.court.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.emoji_events_outlined,
                  color: AppColors.court,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Seeding',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: AppColors.navy,
                  ),
                ),
              ),
              if (locked)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.orange.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Locked',
                    style: TextStyle(
                      color: AppColors.orange,
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            tournament.drawMode.description,
            style: TextStyle(
              color: AppColors.textSecondary,
              height: 1.4,
              fontSize: 13,
            ),
          ),
          if (tournament.categories.length > 1) ...[
            const SizedBox(height: 14),
            DropdownButtonFormField<LeaderboardCategory>(
              // ignore: deprecated_member_use
              value: tournament.categories.contains(category)
                  ? category
                  : tournament.categories.first,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Category',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.category_outlined),
              ),
              items: [
                for (final c in tournament.categories)
                  DropdownMenuItem(
                    value: c,
                    child: Text(
                      '${c.shortLabel} · ${c.label}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: widget.onCategoryChanged == null
                  ? null
                  : (c) {
                      if (c == null) return;
                      _search.clear();
                      setState(() => _query = '');
                      widget.onCategoryChanged!(c);
                    },
            ),
          ],
          const SizedBox(height: 14),
          DropdownButtonFormField<DrawMode>(
            // ignore: deprecated_member_use
            value: tournament.drawMode,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Draw type',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.tune_outlined),
            ),
            items: [
              for (final m in DrawMode.values)
                DropdownMenuItem(
                  value: m,
                  child: Text(m.label),
                ),
            ],
            onChanged: locked
                ? null
                : (sel) {
                    if (sel == null) return;
                    final err = state.setTournamentDrawMode(
                      tournament.id,
                      sel,
                    );
                    if (err != null && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(err)),
                      );
                    }
                  },
          ),
          if (locked) ...[
            const SizedBox(height: 10),
            Text(
              'Seeding is locked while the draw exists. Use Regenerate on the '
              'format panel to unlock and redraw.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
          ],
          if (tournament.drawMode == DrawMode.seeded) ...[
            const SizedBox(height: 16),
            PlayerMatchSearchField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v),
              label: 'Search players to seed',
              hint: 'Player or partner name',
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    entrants.isEmpty
                        ? 'No confirmed entrants yet'
                        : '$seededCount of ${entrants.length} seeded · '
                            'unseeded players are placed randomly'
                            '${_query.trim().isNotEmpty ? ' · ${shown.length} shown' : ''}',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (!locked && seededCount > 0)
                  TextButton(
                    onPressed: () {
                      final err = state.clearCategorySeeds(
                        tournament.id,
                        category,
                      );
                      if (err != null && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(err)),
                        );
                      }
                    },
                    child: const Text('Clear seeds'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (entrants.isEmpty)
              Text(
                'Add confirmed players first, then assign Seed 1, 2, 3…',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
              )
            else if (shown.isEmpty)
              EmptyStateBox('No player matches "${_query.trim()}".')
            else
              ...shown.map(
                (r) => _SeedRow(
                  registration: r,
                  entrantCount: entrants.length,
                  locked: locked,
                  usedSeeds: {
                    for (final e in entrants)
                      if (e.seed != null && e.userId != r.userId) e.seed!,
                  },
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _SeedRow extends StatelessWidget {
  final Registration registration;
  final int entrantCount;
  final bool locked;
  final Set<int> usedSeeds;

  const _SeedRow({
    required this.registration,
    required this.entrantCount,
    required this.locked,
    required this.usedSeeds,
  });

  @override
  Widget build(BuildContext context) {
    final r = registration;
    final options = <int?>[null];
    for (var s = 1; s <= entrantCount; s++) {
      if (!usedSeeds.contains(s) || r.seed == s) options.add(s);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              r.displayName,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.navy,
              ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 132,
            child: DropdownButtonFormField<int?>(
              // ignore: deprecated_member_use
              value: r.seed,
              isExpanded: true,
              decoration: const InputDecoration(
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                border: OutlineInputBorder(),
                labelText: 'Seed',
              ),
              items: [
                for (final s in options)
                  DropdownMenuItem(
                    value: s,
                    child: Text(s == null ? 'None' : 'Seed $s'),
                  ),
              ],
              onChanged: locked
                  ? null
                  : (value) {
                      final err = AppState.instance.setRegistrationSeed(
                        tournamentId: r.tournamentId,
                        userId: r.userId,
                        category: r.category,
                        seed: value,
                      );
                      if (err != null && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(err)),
                        );
                      }
                    },
            ),
          ),
        ],
      ),
    );
  }
}
