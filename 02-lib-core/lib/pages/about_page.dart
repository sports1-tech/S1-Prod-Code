import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme.dart';
import '../widgets/app_shell.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      body: Column(
        children: [
          const _AboutHero(),
          PageWidth(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 8),
            child: Column(
              children: const [
                _Flow(),
                SizedBox(height: 18),
                _Audiences(),
              ],
            ),
          ),
          const PageWidth(child: _HostBand()),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

class _AboutHero extends StatelessWidget {
  const _AboutHero();

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Colors.black,
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: _GridPainter())),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: Padding(
                padding:
                    EdgeInsets.fromLTRB(24, wide ? 72 : 48, 24, wide ? 64 : 44),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.lime.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                            color: AppColors.lime.withValues(alpha: 0.45)),
                      ),
                      child: Text(
                        'ABOUT SPORTS1',
                        style: TextStyle(
                          color: AppColors.lime,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Built for badminton.\nDesigned for the crowd.',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: wide ? 52 : 34,
                        height: 1.05,
                        letterSpacing: -1,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Text(
                        'sports1 helps clubs, colleges and local organizers run a tournament from the first post to the last point — publish the event, take registrations, and tap the score so every phone in the hall updates.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: wide ? 17 : 15.5,
                          height: 1.55,
                          fontWeight: FontWeight.w500,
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

class _Flow extends StatelessWidget {
  const _Flow();

  static const _steps = [
    ('01', 'Publish', 'Put the event, categories, and venue on one page.'),
    (
      '02',
      'Register',
      'Players join from that page. Spectators can just watch.'
    ),
    (
      '03',
      'Score',
      'The organiser taps each point. Phones update on the next rally.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 800;
        final cards = [
          for (final step in _steps)
            _StepCard(index: step.$1, title: step.$2, body: step.$3),
        ];
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: AppColors.divider),
          ),
          child: wide
              ? IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < cards.length; i++) ...[
                        if (i > 0)
                          VerticalDivider(
                              width: 1, color: AppColors.divider),
                        Expanded(child: cards[i]),
                      ],
                    ],
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < cards.length; i++) ...[
                      if (i > 0)
                        Divider(height: 1, color: AppColors.divider),
                      cards[i],
                    ],
                  ],
                ),
        );
      },
    );
  }
}

class _StepCard extends StatelessWidget {
  final String index;
  final String title;
  final String body;

  const _StepCard({
    required this.index,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            index,
            style: TextStyle(
              color: AppColors.court,
              fontWeight: FontWeight.w800,
              fontSize: 13,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 22,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: TextStyle(
              color: AppColors.textSecondary,
              height: 1.45,
              fontSize: 14.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _Audiences extends StatelessWidget {
  const _Audiences();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 800;
        final cards = [
          const _AudienceCard(
            kicker: 'Organisers',
            title: 'One desk for the whole event.',
            body:
                'Create the tournament, open entries, and run the court from your phone. The scoreboard is the source of truth.',
            icon: Icons.dashboard_outlined,
          ),
          const _AudienceCard(
            kicker: 'Players & fans',
            title: 'Show up. Follow the point.',
            body:
                'Browse tournaments without an account. Sign in when you register, then follow the draw from any phone.',
            icon: Icons.groups_outlined,
          ),
        ];
        if (!wide) {
          return Column(
            children: [
              cards[0],
              const SizedBox(height: 12),
              cards[1],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 12),
            Expanded(child: cards[1]),
          ],
        );
      },
    );
  }
}

class _AudienceCard extends StatelessWidget {
  final String kicker;
  final String title;
  final String body;
  final IconData icon;

  const _AudienceCard({
    required this.kicker,
    required this.title,
    required this.body,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
      decoration: BoxDecoration(
        color: const Color(0xFFF4FBFA),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFD7EDEA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFD7EDEA)),
            ),
            child: Icon(icon, color: AppColors.courtDark, size: 22),
          ),
          const SizedBox(height: 16),
          Text(
            kicker.toUpperCase(),
            style: TextStyle(
              color: AppColors.courtDark,
              fontWeight: FontWeight.w800,
              fontSize: 11,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 22,
              height: 1.2,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: TextStyle(
              color: AppColors.textSecondary,
              height: 1.5,
              fontSize: 14.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _HostBand extends StatelessWidget {
  const _HostBand();

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Ready to host?',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 26,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Tell sports1 about your tournament. We will help you open registrations and put the scores on every phone.',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.72),
            height: 1.5,
            fontSize: 15,
          ),
        ),
      ],
    );
    final button = FilledButton(
      onPressed: () => context.go('/organizer'),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.lime,
        foregroundColor: AppColors.ink,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
      ),
      child: const Text('Host a tournament'),
    );
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
          horizontal: wide ? 36 : 22, vertical: wide ? 32 : 24),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(28),
      ),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: copy),
                const SizedBox(width: 28),
                button,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                copy,
                const SizedBox(height: 18),
                button,
              ],
            ),
    );
  }
}

class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..strokeWidth = 1;
    const gap = 48.0;
    for (var x = 0.0; x < size.width; x += gap) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y < size.height; y += gap) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
