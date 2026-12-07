import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../theme/app_theme.dart';
import '../common.dart';

class InfoTab extends StatefulWidget {
  final Player player;

  const InfoTab({super.key, required this.player});

  @override
  State<InfoTab> createState() => _InfoTabState();
}

class _InfoTabState extends State<InfoTab> {
  Discipline discipline = Discipline.singles;

  @override
  Widget build(BuildContext context) {
    final season = widget.player.stats.season[discipline]!;
    final career = widget.player.stats.career[discipline]!;
    final year = DateTime.now().year.toString();

    return SoftCard(
      child: Column(
        children: [
          const SectionTitle('Overview'),
          const SizedBox(height: 12),
          PopupMenuButton<Discipline>(
            initialValue: discipline,
            onSelected: (d) => setState(() => discipline = d),
            itemBuilder: (_) => [
              for (final d in Discipline.values)
                PopupMenuItem(value: d, child: Text(d.label)),
            ],
            child: PillButton(
              label: discipline.label,
              icon: Icons.keyboard_arrow_down,
              onTap: null,
            ),
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoCol = constraints.maxWidth >= 520;
              final cells = [
                _StatCell(header: year, record: season.record, events: season.events),
                _StatCell(header: 'Career', record: career.record, events: career.events),
              ];
              if (twoCol) {
                return Row(
                  children: [
                    Expanded(child: cells[0]),
                    const SizedBox(width: 12),
                    Expanded(child: cells[1]),
                  ],
                );
              }
              return Column(
                children: [
                  cells[0],
                  const SizedBox(height: 12),
                  cells[1],
                ],
              );
            },
          ),
          const SizedBox(height: 28),
          const Divider(),
          const SizedBox(height: 20),
          Text(
            'Build your profile page!',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.emoji_events, color: AppColors.navy, size: 42),
              SizedBox(width: 18),
              _MiniBars(),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Take part in tournaments or leagues, visit the calendar, play matches or enter a private match — so you will see more data on this page (Rating, Ranking, Opponents, Latest played event).',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  final String header;
  final String record;
  final int events;

  const _StatCell({
    required this.header,
    required this.record,
    required this.events,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.navyFill,
            borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
          ),
          child: Text(
            header,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 22),
          color: AppColors.surfaceMuted,
          child: Column(
            children: [
              Text(
                record,
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              Text('W-L', style: TextStyle(color: AppColors.textSecondary)),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 22),
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border.all(color: AppColors.divider),
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
          ),
          child: Column(
            children: [
              Text(
                '$events',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              Text('event participation',
                  style: TextStyle(color: AppColors.textSecondary)),
            ],
          ),
        ),
      ],
    );
  }
}

class _MiniBars extends StatelessWidget {
  const _MiniBars();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _Bar(h: 28, color: AppColors.navy),
        SizedBox(width: 6),
        _Bar(h: 48, color: AppColors.green),
        SizedBox(width: 6),
        _Bar(h: 36, color: AppColors.navy),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  final double h;
  final Color color;

  const _Bar({required this.h, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: h,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }
}
