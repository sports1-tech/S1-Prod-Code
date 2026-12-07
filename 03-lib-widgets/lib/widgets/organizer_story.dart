import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme.dart';
import 'brand_logo.dart';
import 'live_ui.dart';

/// Organiser screens on the home page. Arrows move between the four slides.
class OrganizerStory extends StatefulWidget {
  /// Off on the Host page, where "Open organiser" would reopen the same page.
  final bool showHostButton;

  const OrganizerStory({super.key, this.showHostButton = true});

  @override
  State<OrganizerStory> createState() => _OrganizerStoryState();
}

class _OrganizerStoryState extends State<OrganizerStory> {
  static const _steps = [
    (
      Icons.add_box_outlined,
      'Create',
      'Name the event, choose categories, and publish.',
    ),
    (
      Icons.how_to_reg_outlined,
      'Registrations',
      'Players join and pay from the tournament page.',
    ),
    (
      Icons.account_tree_outlined,
      'Draw',
      'Fixtures drop onto the bracket automatically.',
    ),
    (
      Icons.sports_tennis,
      'Live score',
      'Every rally updates the board for the hall.',
    ),
  ];

  int _step = 0;

  bool get _wide => MediaQuery.sizeOf(context).width >= 760;

  void _go(int next) {
    if (next < 0 || next >= _steps.length || next == _step) return;
    setState(() => _step = next);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: _band(child: _wide ? _panel(_step) : _phonePanel(_step)),
    );
  }

  Widget _slideArrow({
    required IconData icon,
    required String tooltip,
    required bool enabled,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: enabled ? onPressed : null,
      icon: Icon(icon),
      color: Colors.white,
      disabledColor: Colors.white24,
      iconSize: 32,
    );
  }

  Widget _controls() {
    return Row(
      children: [
        _slideArrow(
          icon: Icons.chevron_left,
          tooltip: 'Previous',
          enabled: _step > 0,
          onPressed: () => _go(_step - 1),
        ),
        Expanded(child: _SlideMeter(step: _step)),
        _slideArrow(
          icon: Icons.chevron_right,
          tooltip: 'Next',
          enabled: _step < _steps.length - 1,
          onPressed: () => _go(_step + 1),
        ),
      ],
    );
  }

  Widget _phonePanel(int step) {
    final current = _steps[step];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _controls(),
          const SizedBox(height: 4),
          Text(
            'FOR TOURNAMENT ORGANISER',
            style: TextStyle(
              color: AppColors.lime,
              fontWeight: FontWeight.w800,
              fontSize: 11,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Run the event from one screen.',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 22,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 8),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            child: Column(
              key: ValueKey(step),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${step + 1}  ${current.$2}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  current.$3,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 12.5,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _Stage(step: step, appear: 1),
          if (widget.showHostButton) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: () => context.go('/organizer'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF0F1A16),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.dashboard_outlined, size: 18),
                label: const Text(
                  'Open organiser',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _band({required Widget child, double? height}) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 32,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF071510),
                Color(0xFF123F36),
                Color(0xFF0B2A28),
              ],
            ),
          ),
          child: height == null
              ? child
              : SizedBox(height: height, width: double.infinity, child: child),
        ),
      ),
    );
  }

  Widget _panel(int step) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _controls(),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 760;
              final copy = _Copy(
                steps: _steps,
                step: step,
                onHost: widget.showHostButton
                    ? () => context.go('/organizer')
                    : null,
              );
              final stage = _Stage(step: step, appear: 1);
              if (!wide) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    copy,
                    const SizedBox(height: 22),
                    stage,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(flex: 5, child: copy),
                  const SizedBox(width: 28),
                  Expanded(flex: 6, child: stage),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SlideMeter extends StatelessWidget {
  final int step;
  const _SlideMeter({required this.step});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < 4; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: SizedBox(
                height: 4,
                child: ColoredBox(
                  color: i <= step
                      ? AppColors.lime
                      : Colors.white.withValues(alpha: 0.12),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(width: 12),
        Text(
          '${step + 1} / 4',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.7),
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

class _Copy extends StatelessWidget {
  final List<(IconData, String, String)> steps;
  final int step;
  final VoidCallback? onHost;

  const _Copy({
    required this.steps,
    required this.step,
    required this.onHost,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'FOR TOURNAMENT ORGANISER',
          style: TextStyle(
            color: AppColors.lime,
            fontWeight: FontWeight.w800,
            fontSize: 12,
            letterSpacing: 1.3,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Run the event from one screen.',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 28,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Create, take entries, publish the draw, and score live. Use the arrows to move through the organiser screens.',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.72),
            fontSize: 14.5,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 22),
        for (var i = 0; i < steps.length; i++)
          _StepRow(
            index: i,
            icon: steps[i].$1,
            title: steps[i].$2,
            caption: steps[i].$3,
            active: i == step,
            done: i < step,
          ),
        if (onHost != null) ...[
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: onHost,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF0F1A16),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            ),
            icon: const Icon(Icons.dashboard_outlined, size: 18),
            label: const Text(
              'Open organiser',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  final int index;
  final IconData icon;
  final String title;
  final String caption;
  final bool active;
  final bool done;

  const _StepRow({
    required this.index,
    required this.icon,
    required this.title,
    required this.caption,
    required this.active,
    required this.done,
  });

  @override
  Widget build(BuildContext context) {
    final color = active || done ? AppColors.lime : Colors.white38;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: active
                      ? AppColors.lime
                      : Colors.white.withValues(alpha: 0.06),
                  shape: BoxShape.circle,
                  border: Border.all(color: color),
                ),
                child: Icon(
                  done ? Icons.check : icon,
                  size: 14,
                  color: active ? AppColors.textPrimary : color,
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 240),
              opacity: active || done ? 1 : 0.45,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${index + 1}  $title',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    caption,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.65),
                      fontSize: 12.5,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stage extends StatelessWidget {
  final int step;
  final double appear;

  const _Stage({
    required this.step,
    required this.appear,
  });

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 760;
    final frame = DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 28,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: const Color(0xFF0F1A16),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: const Row(
                children: [
                  BrandLogo(onDark: true, height: 16),
                  Spacer(),
                  Text(
                    'Organiser',
                    style: TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 360),
                child: switch (step) {
                  0 =>
                    _CreateScene(key: const ValueKey('create'), appear: appear),
                  1 => _EntriesScene(
                      key: const ValueKey('entries'), appear: appear),
                  2 => _DrawScene(key: const ValueKey('draw'), appear: appear),
                  _ =>
                    _ScoreScene(key: const ValueKey('score'), appear: appear),
                },
              ),
            ),
          ],
        ),
      ),
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: narrow
            ? SizedBox(height: 460, child: frame)
            : AspectRatio(aspectRatio: 1.15, child: frame),
      ),
    );
  }
}

class _CreateScene extends StatelessWidget {
  final double appear;
  const _CreateScene({super.key, required this.appear});

  @override
  Widget build(BuildContext context) {
    final chips = ['MS', 'WS', 'MD', 'XD'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Tournament details',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
          const SizedBox(height: 12),
          _field('Tournament Name *', appear > 0.15, 'Your event'),
          const SizedBox(height: 8),
          _field('Venue address', appear > 0.35, 'Your venue'),
          const SizedBox(height: 14),
          const Text(
            'Tournament categories',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < chips.length; i++)
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 200),
                  opacity: appear > 0.2 + i * 0.12 ? 1 : 0.25,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: appear > 0.2 + i * 0.12
                          ? const Color(0xFF0F1A16)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      chips[i],
                      style: TextStyle(
                        color: appear > 0.2 + i * 0.12
                            ? Colors.white
                            : AppColors.textPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const Spacer(),
          Align(
            alignment: Alignment.centerRight,
            child: AnimatedScale(
              scale: appear > 0.7 ? 1 : 0.92,
              duration: const Duration(milliseconds: 200),
              child: FilledButton(
                onPressed: null,
                style: FilledButton.styleFrom(
                  disabledBackgroundColor: const Color(0xFF0F1A16),
                  disabledForegroundColor: Colors.white,
                ),
                child: const Text('Publish'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(String label, bool filled, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 11)),
        const SizedBox(height: 4),
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          height: 28,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            border: Border(
                bottom: BorderSide(
                    color: filled ? AppColors.court : const Color(0xFFE2E8F0))),
          ),
          child: filled
              ? Text(value,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 13))
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _EntriesScene extends StatelessWidget {
  final double appear;
  const _EntriesScene({super.key, required this.appear});

  @override
  Widget build(BuildContext context) {
    const rows = ['Men\'s Singles', 'Women\'s Singles', 'Mixed Doubles'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Registrations',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
          const SizedBox(height: 4),
          Text(
            '${(appear * 24).round()} confirmed',
            style: TextStyle(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w700,
                fontSize: 12),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < rows.length; i++)
            AnimatedSlide(
              duration: const Duration(milliseconds: 280),
              offset: Offset(appear > i * 0.22 ? 0 : 0.08, 0),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 280),
                opacity: appear > i * 0.22 ? 1 : 0,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.person_outline,
                          size: 18, color: Color(0xFF111111)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          rows[i],
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDDF3E6),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'Paid',
                          style: TextStyle(
                            color: Color(0xFF1C7A4B),
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DrawScene extends StatelessWidget {
  final double appear;
  const _DrawScene({super.key, required this.appear});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Draw',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _box('MS', appear > 0.1),
                      _box('WS', appear > 0.28),
                      _box('MD', appear > 0.46),
                      _box('XD', appear > 0.64),
                    ],
                  ),
                ),
                SizedBox(
                  width: 36,
                  child: CustomPaint(
                    painter: _ElbowPainter(progress: appear),
                    child: const SizedBox.expand(),
                  ),
                ),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _box('Semi', appear > 0.55),
                      _box('Final', appear > 0.8),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _box(String label, bool on) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: on ? 1 : 0.2,
      child: Container(
        width: double.infinity,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border:
              Border.all(color: const Color(0xFF111111), width: on ? 1.6 : 1),
        ),
        child: Text(label,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
      ),
    );
  }
}

class _ElbowPainter extends CustomPainter {
  final double progress;
  const _ElbowPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color =
          const Color(0xFF111111).withValues(alpha: progress.clamp(0.2, 1))
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final mid = size.width * 0.55;
    canvas.drawLine(
        Offset(0, size.height * 0.2), Offset(mid, size.height * 0.2), paint);
    canvas.drawLine(
        Offset(0, size.height * 0.4), Offset(mid, size.height * 0.4), paint);
    canvas.drawLine(
        Offset(mid, size.height * 0.2), Offset(mid, size.height * 0.4), paint);
    canvas.drawLine(Offset(mid, size.height * 0.3),
        Offset(size.width, size.height * 0.3), paint);
    canvas.drawLine(
        Offset(0, size.height * 0.65), Offset(mid, size.height * 0.65), paint);
    canvas.drawLine(
        Offset(0, size.height * 0.85), Offset(mid, size.height * 0.85), paint);
    canvas.drawLine(Offset(mid, size.height * 0.65),
        Offset(mid, size.height * 0.85), paint);
    canvas.drawLine(Offset(mid, size.height * 0.75),
        Offset(size.width, size.height * 0.75), paint);
  }

  @override
  bool shouldRepaint(covariant _ElbowPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _ScoreScene extends StatelessWidget {
  final double appear;
  const _ScoreScene({super.key, required this.appear});

  @override
  Widget build(BuildContext context) {
    final points = appear > 0.55 ? 12 : 11;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        children: [
          Row(
            children: [
              const LiveBadge(label: 'LIVE', fontSize: 11),
              const SizedBox(width: 8),
              const Text('Court 1  ·  MS',
                  style: TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _side('Side A', points, true),
              const Text('–',
                  style: TextStyle(fontSize: 22, color: Color(0xFF94A3B8))),
              _side('Side B', 9, false),
            ],
          ),
          const Spacer(),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: appear > 0.55
                  ? const Color(0xFF1F5A43)
                  : const Color(0xFFE9D6B4),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              appear > 0.55 ? 'Point added' : 'Tap to score',
              style: TextStyle(
                color: appear > 0.55 ? Colors.white : const Color(0xFF2F261A),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _side(String label, int score, bool serving) {
    return Column(
      children: [
        Text(label,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 4),
        Text(
          '$score',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 40,
            color: serving ? const Color(0xFF1F5A43) : AppColors.textPrimary,
            height: 1,
          ),
        ),
      ],
    );
  }
}
