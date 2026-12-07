import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/tournament_standings.dart';

/// Fixture-style standing chart — cards in a grid, not a spreadsheet table.
class StandingChartGrid extends StatelessWidget {
  final List<FormatStandingRow> rows;
  final bool league;
  final String? title;

  const StandingChartGrid({
    super.key,
    required this.rows,
    this.league = false,
    this.title,
  });

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) ...[
          Text(
            title!,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: AppColors.court,
            ),
          ),
          const SizedBox(height: 10),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 900
                ? 4
                : (constraints.maxWidth >= 600 ? 3 : 2);
            final gap = 12.0;
            final w = (constraints.maxWidth - (cols - 1) * gap) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (var i = 0; i < rows.length; i++)
                  SizedBox(
                    width: w,
                    child: StandingChartCard(
                      rank: i + 1,
                      row: rows[i],
                      league: league,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Single standing entry styled like [Score7MatchCard] match fixtures.
class StandingChartCard extends StatelessWidget {
  final int rank;
  final FormatStandingRow row;
  final bool league;

  const StandingChartCard({
    super.key,
    required this.rank,
    required this.row,
    this.league = false,
  });

  Color get _rankColor {
    if (rank == 1) return AppColors.orange;
    if (rank == 2) return AppColors.textSecondary;
    if (rank == 3) return const Color(0xFFCD7F32);
    return AppColors.court;
  }

  @override
  Widget build(BuildContext context) {
    final top = rank <= 3;
    final borderColor = top
        ? _rankColor.withValues(alpha: 0.7)
        : AppColors.court.withValues(alpha: 0.45);

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: borderColor, width: top ? 2 : 1),
        borderRadius: BorderRadius.circular(10),
        color: AppColors.surface,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: top
                        ? _rankColor.withValues(alpha: 0.15)
                        : AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$rank',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                      color: top ? _rankColor : AppColors.navy,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    row.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      color: AppColors.navy,
                      height: 1.25,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${row.points}',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 20,
                        color: top ? _rankColor : AppColors.court,
                        height: 1,
                      ),
                    ),
                    Text(
                      league ? 'pts' : 'wins',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Divider(height: 1, color: AppColors.divider),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              children: [
                _StatChip(label: 'P', value: '${row.played}'),
                _StatChip(label: 'W', value: '${row.won}'),
                _StatChip(label: 'L', value: '${row.lost}'),
                _StatChip(
                  label: 'GD',
                  value: row.gamesDiff >= 0
                      ? '+${row.gamesDiff}'
                      : '${row.gamesDiff}',
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.surfaceMuted.withValues(alpha: 0.85),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(9),
              ),
            ),
            child: Text(
              'GW ${row.gamesWon} · GL ${row.gamesLost} · '
              'PF ${row.rallyPointsFor} · PA ${row.rallyPointsAgainst}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final String value;

  const _StatChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact summary of who topped each group — Name · Won · Lost · Points.
class GroupToppersSummary extends StatelessWidget {
  final Map<String, List<FormatStandingRow>> groupStandings;
  final bool league;

  const GroupToppersSummary({
    super.key,
    required this.groupStandings,
    this.league = false,
  });

  static final _headerStyle = TextStyle(
    fontWeight: FontWeight.w800,
    fontSize: 11,
    color: AppColors.textSecondary,
    letterSpacing: 0.3,
  );

  @override
  Widget build(BuildContext context) {
    final toppers = <({String group, FormatStandingRow row})>[];
    final keys = groupStandings.keys.toList()..sort();
    for (final key in keys) {
      final rows = groupStandings[key]!;
      if (rows.isEmpty) continue;
      // Single pool uses key "All" — still show the table leader.
      final label = key == 'All' ? '1' : key;
      toppers.add((group: label, row: rows.first));
    }
    if (toppers.isEmpty) return const SizedBox.shrink();

    final multiGroup = groupStandings.keys.any((k) => k != 'All');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 4,
              height: 22,
              decoration: BoxDecoration(
                color: AppColors.orange,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Group toppers',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                  color: AppColors.navy,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          multiGroup
              ? '1st in each group · Name · Won · Lost · Points'
              : 'Pool leader · Name · Won · Lost · Points',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12.5,
          ),
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.orange.withValues(alpha: 0.35)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0A0F172A),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                decoration: BoxDecoration(
                  color: AppColors.orange.withValues(alpha: 0.08),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(11),
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 38,
                      child: Text('Grp', style: _headerStyle),
                    ),
                    Expanded(
                      child: Text('Name', style: _headerStyle),
                    ),
                    SizedBox(
                      width: 48,
                      child: Text(
                        'Won',
                        textAlign: TextAlign.center,
                        style: _headerStyle,
                      ),
                    ),
                    SizedBox(
                      width: 48,
                      child: Text(
                        'Lost',
                        textAlign: TextAlign.center,
                        style: _headerStyle,
                      ),
                    ),
                    SizedBox(
                      width: 56,
                      child: Text(
                        'Points',
                        textAlign: TextAlign.right,
                        style: _headerStyle,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: AppColors.divider),
              for (var i = 0; i < toppers.length; i++) ...[
                if (i > 0) Divider(height: 1, color: AppColors.divider),
                _TopperRow(
                  groupLabel: toppers[i].group,
                  row: toppers[i].row,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _TopperRow extends StatelessWidget {
  final String groupLabel;
  final FormatStandingRow row;

  const _TopperRow({
    required this.groupLabel,
    required this.row,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          SizedBox(
            width: 38,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  groupLabel,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                    color: AppColors.orange,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Text(
              row.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: AppColors.navy,
              ),
            ),
          ),
          SizedBox(
            width: 48,
            child: Text(
              '${row.won}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: AppColors.navy,
              ),
            ),
          ),
          SizedBox(
            width: 48,
            child: Text(
              '${row.lost}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: AppColors.navy,
              ),
            ),
          ),
          SizedBox(
            width: 56,
            child: Text(
              '${row.points}',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 16,
                color: AppColors.court,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
