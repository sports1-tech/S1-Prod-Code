import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Celebratory confirmation shown right after a player registers.
class RegistrationSuccessDialog extends StatefulWidget {
  final String tournamentName;
  final String categoryLabel;

  /// Offline UPI entries wait for the host to confirm the payment.
  final bool awaitingPayment;

  const RegistrationSuccessDialog({
    super.key,
    required this.tournamentName,
    required this.categoryLabel,
    this.awaitingPayment = false,
  });

  static Future<void> show(
    BuildContext context, {
    required String tournamentName,
    required String categoryLabel,
    bool awaitingPayment = false,
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Registration done',
      barrierColor: Colors.black.withValues(alpha: 0.55),
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => RegistrationSuccessDialog(
        tournamentName: tournamentName,
        categoryLabel: categoryLabel,
        awaitingPayment: awaitingPayment,
      ),
      transitionBuilder: (_, anim, __, child) => FadeTransition(
        opacity: anim,
        child: ScaleTransition(
          scale: Tween(begin: 0.92, end: 1.0).animate(
            CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
          ),
          child: child,
        ),
      ),
    );
  }

  @override
  State<RegistrationSuccessDialog> createState() =>
      _RegistrationSuccessDialogState();
}

class _RegistrationSuccessDialogState extends State<RegistrationSuccessDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title =
        widget.awaitingPayment ? 'Registration submitted!' : 'Registration done!';
    final detail = widget.awaitingPayment
        ? 'The host will confirm your payment shortly.'
        : "You're in. See you on court!";

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 132,
                    height: 132,
                    child: AnimatedBuilder(
                      animation: _c,
                      builder: (_, __) => CustomPaint(
                        painter: _SuccessPainter(_c.value),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  FadeTransition(
                    opacity: CurvedAnimation(
                      parent: _c,
                      curve: const Interval(0.45, 0.8),
                    ),
                    child: Column(
                      children: [
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${widget.categoryLabel} · ${widget.tournamentName}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.court,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          detail,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.court.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.notifications_active_outlined,
                                color: AppColors.court,
                                size: 22,
                              ),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Visit the sports1 app for more updates — '
                                  'fixtures, match times and live scores '
                                  'will appear here. Your e-certificate will be '
                                  'on your profile once the tournament ends.',
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.4,
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () => Navigator.of(context).pop(),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.buttonBg,
                              foregroundColor: AppColors.buttonFg,
                              padding: EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(
                              'Got it',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Circle pops in, the tick draws itself, then confetti bursts outward.
class _SuccessPainter extends CustomPainter {
  final double t;

  _SuccessPainter(this.t);

  static final _confettiColors = [
    AppColors.lime,
    AppColors.orange,
    AppColors.blue,
    AppColors.court,
    AppColors.live,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final maxR = size.width * 0.32;

    final pop = Curves.elasticOut
        .transform((t / 0.45).clamp(0.0, 1.0));
    final r = maxR * pop;
    canvas.drawCircle(
      center,
      r * 1.18,
      Paint()..color = AppColors.court.withValues(alpha: 0.12),
    );
    canvas.drawCircle(center, r, Paint()..color = AppColors.court);

    final tick = Curves.easeOut.transform(((t - 0.3) / 0.3).clamp(0.0, 1.0));
    if (tick > 0) {
      final path = Path()
        ..moveTo(center.dx - maxR * 0.42, center.dy + maxR * 0.02)
        ..lineTo(center.dx - maxR * 0.1, center.dy + maxR * 0.34)
        ..lineTo(center.dx + maxR * 0.46, center.dy - maxR * 0.3);
      final metric = path.computeMetrics().first;
      canvas.drawPath(
        metric.extractPath(0, metric.length * tick),
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = maxR * 0.16
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    final burst = ((t - 0.4) / 0.6).clamp(0.0, 1.0);
    if (burst > 0 && burst < 1) {
      const pieces = 14;
      final travel = Curves.easeOutCubic.transform(burst);
      final fade = 1 - Curves.easeIn.transform(burst);
      for (var i = 0; i < pieces; i++) {
        final angle = (i / pieces) * math.pi * 2 + 0.2;
        final dist = maxR * (1.15 + 0.75 * travel + (i.isEven ? 0.12 : 0));
        final p = center + Offset(math.cos(angle), math.sin(angle)) * dist;
        final paint = Paint()
          ..color = _confettiColors[i % _confettiColors.length]
              .withValues(alpha: fade);
        if (i % 3 == 0) {
          canvas.drawCircle(p, 3.2, paint);
        } else {
          canvas.save();
          canvas.translate(p.dx, p.dy);
          canvas.rotate(angle + travel * 3);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(-4, -1.6, 8, 3.2),
              const Radius.circular(1.5),
            ),
            paint,
          );
          canvas.restore();
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SuccessPainter old) => old.t != t;
}
