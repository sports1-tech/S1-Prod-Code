import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../data/mock_data.dart';
import '../../models/models.dart';
import '../../theme/app_theme.dart';
import '../common.dart';

class MatchesTab extends StatefulWidget {
  final List<MatchRecord> matches;

  const MatchesTab({super.key, required this.matches});

  @override
  State<MatchesTab> createState() => _MatchesTabState();
}

class _MatchesTabState extends State<MatchesTab> {
  String query = '';
  bool upcomingOpen = true;
  bool historyOpen = true;

  @override
  Widget build(BuildContext context) {
    final filtered = query.trim().isEmpty
        ? widget.matches
        : widget.matches.where((m) {
            final q = query.toLowerCase();
            return m.home.label.toLowerCase().contains(q) ||
                m.away.label.toLowerCase().contains(q) ||
                m.eventName.toLowerCase().contains(q);
          }).toList();

    final upcoming = filtered.where((m) => m.upcoming).toList();
    final history = filtered.where((m) => !m.upcoming).toList();

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            decoration: const InputDecoration(
              hintText: 'Search for a player',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (v) => setState(() => query = v),
          ),
          const SizedBox(height: 20),
          _ExpandSection(
            title: 'Upcoming',
            open: upcomingOpen,
            onToggle: () => setState(() => upcomingOpen = !upcomingOpen),
            child: upcoming.isEmpty
                ? const EmptyStateBox('List is empty')
                : Column(
                    children: [
                      for (final m in upcoming) ...[
                        MatchCard(match: m),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ),
          ),
          const SizedBox(height: 18),
          _ExpandSection(
            title: 'History',
            open: historyOpen,
            onToggle: () => setState(() => historyOpen = !historyOpen),
            child: history.isEmpty
                ? const EmptyStateBox('List is empty')
                : Column(
                    children: [
                      for (final m in history) ...[
                        MatchCard(match: m),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _ExpandSection extends StatelessWidget {
  final String title;
  final bool open;
  final VoidCallback onToggle;
  final Widget child;

  const _ExpandSection({
    required this.title,
    required this.open,
    required this.onToggle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        InkWell(
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                    ),
                  ),
                ),
                Icon(
                  open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                  color: AppColors.navy,
                ),
              ],
            ),
          ),
        ),
        if (open) child,
      ],
    );
  }
}

class MatchCard extends StatelessWidget {
  final MatchRecord match;

  const MatchCard({super.key, required this.match});

  @override
  Widget build(BuildContext context) {
    final resultColor = match.upcoming
        ? AppColors.indigo
        : (match.ownerWon ? AppColors.green : AppColors.red);
    final resultLabel = match.upcoming
        ? 'Upcoming'
        : (match.ownerWon ? 'Won' : 'Lost');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  match.eventName,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.navy,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: resultColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  resultLabel,
                  style: TextStyle(
                    color: resultColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${match.round} · ${Fmt.dateTime(match.date)}',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          Text(
            '${match.location} · ${match.discipline.label}',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked = constraints.maxWidth < 520;
              final sides = Row(
                children: [
                  Expanded(child: _Side(match.home, bold: match.ownerIsHome)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      match.upcoming ? 'vs' : '${match.homeSetsWon} - ${match.awaySetsWon}',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  Expanded(child: _Side(match.away, bold: !match.ownerIsHome, alignEnd: true)),
                ],
              );
              if (stacked || match.sets.isEmpty) return sides;
              return Column(
                children: [
                  sides,
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final s in match.sets)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceMuted,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${s.$1}-${s.$2}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.navy,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Side extends StatelessWidget {
  final MatchSide side;
  final bool bold;
  final bool alignEnd;

  const _Side(this.side, {this.bold = false, this.alignEnd = false});

  @override
  Widget build(BuildContext context) {
    final names = side.playerNames;
    return Column(
      crossAxisAlignment: alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        for (final name in names)
          InkWell(
            onTap: () {
              Player? player;
              for (final p in MockDb.players) {
                if (p.fullName == name) {
                  player = p;
                  break;
                }
              }
              if (player != null) {
                context.go('/player/${player.id}/${player.slug}/info');
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                '${side.countryFlag} $name',
                textAlign: alignEnd ? TextAlign.right : TextAlign.left,
                style: TextStyle(
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
