import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/tournament_models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/leaderboard.dart';
import '../utils/player_profile.dart';
import '../widgets/app_shell.dart';
import '../widgets/common.dart';

/// Overall standings across every tournament — 1 point per match won.
class LeaderboardPage extends StatefulWidget {
  const LeaderboardPage({super.key});

  @override
  State<LeaderboardPage> createState() => _LeaderboardPageState();
}

class _LeaderboardPageState extends State<LeaderboardPage> {
  static const _overallKey = '__overall__';

  String _selectedFilter = _overallKey;
  String _searchQuery = '';

  final _categoryController = TextEditingController(text: 'Overall');

  @override
  void dispose() {
    _categoryController.dispose();
    super.dispose();
  }

  List<_StandingRow> _filterBySearch(List<_StandingRow> rows) {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return rows;
    return [
      for (final r in rows)
        if (r.name.toLowerCase().contains(q)) r,
    ];
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      body: ListenableBuilder(
        listenable: AppState.instance,
        builder: (context, _) {
          final state = AppState.instance;
          const categories = LeaderboardCategory.values;
          final filterValue = _selectedFilter;

          final categoryRows = filterValue == _overallKey
              ? const <LeaderboardRow>[]
              : state.leaderboard(
                  category: LeaderboardCategoryX.parse(filterValue),
                );
          final overallRows = filterValue == _overallKey
              ? state.overallLeaderboard()
              : const <OverallLeaderboardRow>[];
          final showContact = state.canOrganize;
          final contactOf = state.playerContacts();
          final allRows = <_StandingRow>[
            if (filterValue == _overallKey)
              for (var i = 0; i < overallRows.length; i++)
                _StandingRow.of(
                  rank: i + 1,
                  name: overallRows[i].playerName,
                  contact: contactOf(overallRows[i].playerKey),
                  won: overallRows[i].wins,
                  lost: overallRows[i].losses,
                  onTap: () => context.go(
                    playerStatsPath(overallRows[i].playerKey),
                  ),
                )
            else
              for (var i = 0; i < categoryRows.length; i++)
                _StandingRow.of(
                  rank: i + 1,
                  name: categoryRows[i].playerName,
                  contact: contactOf(categoryRows[i].playerKey),
                  won: categoryRows[i].wins,
                  lost: categoryRows[i].losses,
                  onTap: categoryRows[i].playerKey.contains('+')
                      ? null
                      : () => context.go(
                            playerStatsPath(categoryRows[i].playerKey),
                          ),
                ),
          ];
          final tableRows = _filterBySearch(allRows);

          final sectionTitle = filterValue == _overallKey
              ? 'Overall'
              : LeaderboardCategoryX.parse(filterValue).label;
          final playerCount = tableRows.length;
          final hasAnyStandings = allRows.isNotEmpty;
          final searchMiss = hasAnyStandings && tableRows.isEmpty;

          return PageWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SoftCard(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Leaderboard',
                        style:
                            Theme.of(context).textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.navy,
                                ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        filterValue == _overallKey
                            ? 'All tournaments · points = total matches won, across every category'
                            : 'All tournaments · points = total matches won',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 16),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final border = OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: AppColors.divider.withValues(alpha: 0.8),
                            ),
                          );
                          return DropdownMenu<String>(
                            controller: _categoryController,
                            initialSelection: filterValue,
                            width: constraints.maxWidth,
                            menuHeight: 360,
                            label: const Text('Category'),
                            hintText: 'Search categories',
                            leadingIcon: const Icon(Icons.search, size: 20),
                            enableFilter: true,
                            enableSearch: true,
                            requestFocusOnTap: true,
                            inputDecorationTheme: InputDecorationTheme(
                              filled: true,
                              fillColor: AppColors.surfaceMuted,
                              border: border,
                              enabledBorder: border,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                            ),
                            dropdownMenuEntries: [
                              const DropdownMenuEntry(
                                value: _overallKey,
                                label: 'Overall',
                              ),
                              for (final c in categories)
                                DropdownMenuEntry(
                                  value: c.name,
                                  label: c.label,
                                ),
                            ],
                            onSelected: (value) {
                              if (value == null) return;
                              FocusScope.of(context).unfocus();
                              setState(() => _selectedFilter = value);
                            },
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                        child: Row(
                          children: [
                            Text(
                              sectionTitle,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                color: AppColors.navy,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '$playerCount player${playerCount == 1 ? '' : 's'}',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                        child: TextField(
                          onChanged: (value) =>
                              setState(() => _searchQuery = value),
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: 'Search player name',
                            prefixIcon: const Icon(Icons.search, size: 20),
                            filled: true,
                            fillColor: AppColors.surfaceMuted,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: AppColors.divider.withValues(alpha: 0.8),
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: AppColors.divider.withValues(alpha: 0.8),
                              ),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                      if (tableRows.isNotEmpty)
                        Padding(
                          padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
                          child: Text(
                            'Tap a player to see their badminton stats.',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      if (tableRows.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(20),
                          child: EmptyStateBox(
                            searchMiss
                                ? 'No players match “${_searchQuery.trim()}”.'
                                : filterValue == _overallKey
                                    ? 'No finished matches yet.\n'
                                        'Overall ranks players across singles and doubles.'
                                    : 'No finished matches in this category yet.\n'
                                        'Organizers: add a match, set the category, play it out, and finish it.',
                          ),
                        )
                      else
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final wide = constraints.maxWidth >= 760;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (wide)
                                  _TableHeader(showContact: showContact),
                                for (final row in tableRows)
                                  wide
                                      ? _WideStandingTile(
                                          row: row,
                                          showContact: showContact,
                                        )
                                      : _CompactStandingTile(
                                          row: row,
                                          showContact: showContact,
                                        ),
                              ],
                            );
                          },
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _StandingRow {
  final int rank;
  final String id;
  final String name;
  final String email;
  final int won;
  final int lost;
  final VoidCallback? onTap;

  const _StandingRow({
    required this.rank,
    required this.id,
    required this.name,
    required this.email,
    required this.won,
    required this.lost,
    this.onTap,
  });

  factory _StandingRow.of({
    required int rank,
    required String name,
    required ({String id, String email}) contact,
    required int won,
    required int lost,
    VoidCallback? onTap,
  }) =>
      _StandingRow(
        rank: rank,
        id: contact.id.isEmpty ? 'No account' : contact.id,
        name: name,
        email: contact.email.isEmpty ? '—' : contact.email,
        won: won,
        lost: lost,
        onTap: onTap,
      );

  int get points => won;
}

const _wonWidth = 56.0;
const _lostWidth = 56.0;
const _pointsWidth = 64.0;
const _rankWidth = 52.0;
const _chevronWidth = 20.0;

final _headerStyle = TextStyle(
  color: AppColors.textSecondary,
  fontSize: 11.5,
  fontWeight: FontWeight.w800,
  letterSpacing: 0.4,
);

final _idStyle = TextStyle(
  fontFamily: 'monospace',
  fontSize: 12,
  color: AppColors.textSecondary,
);

class _TableHeader extends StatelessWidget {
  final bool showContact;

  const _TableHeader({required this.showContact});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        border: Border(
          top: BorderSide(color: AppColors.divider.withValues(alpha: 0.7)),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
              width: _rankWidth, child: Text('#', style: _headerStyle)),
          if (showContact) ...[
            Expanded(flex: 3, child: Text('UNIQUE ID', style: _headerStyle)),
            SizedBox(width: 12),
          ],
          Expanded(flex: 3, child: Text('NAME', style: _headerStyle)),
          if (showContact) ...[
            SizedBox(width: 12),
            Expanded(flex: 4, child: Text('EMAIL', style: _headerStyle)),
          ],
          SizedBox(
            width: _wonWidth,
            child:
                Text('WON', style: _headerStyle, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: _lostWidth,
            child:
                Text('LOST', style: _headerStyle, textAlign: TextAlign.center),
          ),
          SizedBox(
            width: _pointsWidth,
            child:
                Text('POINTS', style: _headerStyle, textAlign: TextAlign.end),
          ),
          const SizedBox(width: _chevronWidth),
        ],
      ),
    );
  }
}

class _RankBadge extends StatelessWidget {
  final int rank;

  const _RankBadge(this.rank);

  @override
  Widget build(BuildContext context) {
    final medal = rank == 1
        ? AppColors.orange
        : rank == 2
            ? AppColors.textSecondary
            : rank == 3
                ? const Color(0xFFCD7F32)
                : AppColors.court;
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color:
            rank <= 3 ? medal.withValues(alpha: 0.15) : AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$rank',
        style: TextStyle(
          fontWeight: FontWeight.w900,
          color: rank <= 3 ? medal : AppColors.navy,
        ),
      ),
    );
  }
}

class _RowShell extends StatelessWidget {
  final VoidCallback? onTap;
  final Widget child;

  const _RowShell({required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: AppColors.divider.withValues(alpha: 0.7)),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _WideStandingTile extends StatelessWidget {
  final _StandingRow row;

  final bool showContact;

  const _WideStandingTile({required this.row, required this.showContact});

  @override
  Widget build(BuildContext context) {
    return _RowShell(
      onTap: row.onTap,
      child: Row(
        children: [
          SizedBox(
            width: _rankWidth,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _RankBadge(row.rank),
            ),
          ),
          if (showContact) ...[
            Expanded(
              flex: 3,
              child: Tooltip(
                message: row.id,
                child: Text(row.id,
                    overflow: TextOverflow.ellipsis, style: _idStyle),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            flex: 3,
            child: Text(
              row.name,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: AppColors.navy,
              ),
            ),
          ),
          if (showContact) ...[
            const SizedBox(width: 12),
            Expanded(
              flex: 4,
              child: Text(
                row.email,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: AppColors.textSecondary, fontSize: 13),
              ),
            ),
          ],
          SizedBox(
            width: _wonWidth,
            child: Text(
              '${row.won}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.court,
              ),
            ),
          ),
          SizedBox(
            width: _lostWidth,
            child: Text(
              '${row.lost}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          SizedBox(
            width: _pointsWidth,
            child: Text(
              '${row.points}',
              textAlign: TextAlign.end,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 20,
                color: AppColors.navy,
              ),
            ),
          ),
          SizedBox(
            width: _chevronWidth,
            child: row.onTap == null
                ? null
                : Icon(
                    Icons.chevron_right,
                    size: 16,
                    color: AppColors.textSecondary.withValues(alpha: 0.8),
                  ),
          ),
        ],
      ),
    );
  }
}

class _CompactStandingTile extends StatelessWidget {
  final _StandingRow row;

  final bool showContact;

  const _CompactStandingTile({required this.row, required this.showContact});

  @override
  Widget build(BuildContext context) {
    Widget stat(String label, int value, Color color) => Column(
          children: [
            Text(
              '$value',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 16,
                color: color,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        );

    return _RowShell(
      onTap: row.onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _RankBadge(row.rank),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.name,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: AppColors.navy,
                  ),
                ),
                if (showContact) ...[
                  const SizedBox(height: 2),
                  Text(
                    row.email,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'ID: ${row.id}',
                    overflow: TextOverflow.ellipsis,
                    style: _idStyle.copyWith(fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          stat('WON', row.won, AppColors.court),
          const SizedBox(width: 10),
          stat('LOST', row.lost, AppColors.textSecondary),
          const SizedBox(width: 10),
          stat('PTS', row.points, AppColors.navy),
        ],
      ),
    );
  }
}
