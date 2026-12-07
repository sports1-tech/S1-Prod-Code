import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../theme/app_theme.dart';
import '../common.dart';

class SkillTab extends StatelessWidget {
  final Player player;

  const SkillTab({super.key, required this.player});

  @override
  Widget build(BuildContext context) {
    final history = player.skillHistory;
    final min = history.map((p) => p.value).reduce((a, b) => a < b ? a : b);
    final max = history.map((p) => p.value).reduce((a, b) => a > b ? a : b);
    final delta = history.last.value - history.first.value;

    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Skill'),
          const SizedBox(height: 8),
          Text(
            'Live skill rating for ${player.fullName}',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 640;
              final cards = [
                _Metric('Current', player.skillLevel.toStringAsFixed(2), AppColors.green),
                _Metric('12-month low', min.toStringAsFixed(2), AppColors.indigo),
                _Metric('12-month high', max.toStringAsFixed(2), AppColors.blue),
                _Metric(
                  'Change',
                  '${delta >= 0 ? '+' : ''}${delta.toStringAsFixed(2)}',
                  delta >= 0 ? AppColors.green : AppColors.red,
                ),
              ];
              if (wide) {
                return Row(
                  children: [
                    for (var i = 0; i < cards.length; i++) ...[
                      if (i > 0) const SizedBox(width: 12),
                      Expanded(child: cards[i]),
                    ],
                  ],
                );
              }
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final c in cards) SizedBox(width: (constraints.maxWidth - 12) / 2, child: c),
                ],
              );
            },
          ),
          const SizedBox(height: 28),
          Text(
            'Skill history',
            style: TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 180,
            width: double.infinity,
            child: CustomPaint(
              painter: _SkillChartPainter(history),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(Fmt.dateShort(history.first.date),
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              Text(Fmt.dateShort(history.last.date),
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 20),
          SoftCard(
            color: AppColors.surfaceMuted,
            padding: const EdgeInsets.all(16),
            child: Text(
              'Skill level updates after every rated match. Higher skill means stronger recent results against similar opponents.',
              style: TextStyle(color: AppColors.textSecondary, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  final String label;
  final String value;
  final Color accent;

  const _Metric(this.label, this.value, this.accent);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border(left: BorderSide(color: accent, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w800,
              fontSize: 22,
            ),
          ),
        ],
      ),
    );
  }
}

class _SkillChartPainter extends CustomPainter {
  final List<SkillPoint> points;

  _SkillChartPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    final values = points.map((p) => p.value).toList();
    final min = values.reduce((a, b) => a < b ? a : b) - 0.5;
    final max = values.reduce((a, b) => a > b ? a : b) + 0.5;
    final range = (max - min).clamp(0.1, 100.0);

    final path = Path();
    final fill = Path();
    for (var i = 0; i < points.length; i++) {
      final x = size.width * (i / (points.length - 1));
      final y = size.height - ((points[i].value - min) / range) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
        fill.moveTo(x, size.height);
        fill.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fill.lineTo(x, y);
      }
    }
    fill.lineTo(size.width, size.height);
    fill.close();

    final grid = Paint()
      ..color = AppColors.divider
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final y = size.height * (i / 3);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    canvas.drawPath(
      fill,
      Paint()..color = AppColors.green.withValues(alpha: 0.15),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.green
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final dot = Paint()..color = AppColors.navy;
    final last = points.length - 1;
    final lx = size.width;
    final ly = size.height - ((points[last].value - min) / range) * size.height;
    canvas.drawCircle(Offset(lx, ly), 5, dot);
  }

  @override
  bool shouldRepaint(covariant _SkillChartPainter oldDelegate) =>
      oldDelegate.points != points;
}
