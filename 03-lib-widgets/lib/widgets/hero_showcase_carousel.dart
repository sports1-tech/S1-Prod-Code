import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'brand_logo.dart';
import 'live_ui.dart';

/// Full-width animated homepage hero. Add slides by appending to [_slides].
class HeroShowcaseCarousel extends StatefulWidget {
  const HeroShowcaseCarousel({super.key});

  @override
  State<HeroShowcaseCarousel> createState() => _HeroShowcaseCarouselState();
}

class _HeroShowcaseCarouselState extends State<HeroShowcaseCarousel> {
  static const _rotateEvery = Duration(milliseconds: 7800);

  static const _slides = <_HeroSlideSpec>[
    _HeroSlideSpec(_IntroSlide.new),
    _HeroSlideSpec(_JourneySlide.new),
    _HeroSlideSpec(_ScoringSlide.new),
    _HeroSlideSpec(_DiscoverSlide.new),
    _HeroSlideSpec(_CommunitySlide.new),
  ];

  late final PageController _pageController;
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _restartTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _restartTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(_rotateEvery, (_) {
      if (!mounted || !_pageController.hasClients) return;
      final next = (_index + 1) % _slides.length;
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 620),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  void _go(int i) {
    if (!_pageController.hasClients) return;
    _pageController.animateToPage(
      i.clamp(0, _slides.length - 1),
      duration: const Duration(milliseconds: 480),
      curve: Curves.easeInOutCubic,
    );
    _restartTimer();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final height = size.height < 520 ? size.height * 0.62 : 400.0;

    return SizedBox(
      width: double.infinity,
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black,
            ),
          ),
          NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n is ScrollStartNotification) _timer?.cancel();
              if (n is ScrollEndNotification) _restartTimer();
              return false;
            },
            child: PageView.builder(
              controller: _pageController,
              itemCount: _slides.length,
              physics: const NeverScrollableScrollPhysics(),
              onPageChanged: (i) {
                setState(() => _index = i);
                _restartTimer();
              },
              itemBuilder: (context, i) {
                return _slides[i].builder(active: i == _index);
              },
            ),
          ),
          _EdgeArrow(
            left: true,
            onTap: () => _go(_index == 0 ? _slides.length - 1 : _index - 1),
          ),
          _EdgeArrow(
            left: false,
            onTap: () => _go((_index + 1) % _slides.length),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 18,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _slides.length; i++)
                  GestureDetector(
                    onTap: () => _go(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == _index ? 22 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _index
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.32),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroSlideSpec {
  final Widget Function({required bool active}) builder;
  const _HeroSlideSpec(this.builder);
}

class _EdgeArrow extends StatelessWidget {
  final bool left;
  final VoidCallback onTap;

  const _EdgeArrow({required this.left, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: left ? Alignment.centerLeft : Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Material(
          color: AppColors.surface.withValues(alpha: 0.1),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(
                left ? Icons.chevron_left : Icons.chevron_right,
                color: Colors.white.withValues(alpha: 0.85),
                size: 26,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

mixin _ActiveLoop<T extends StatefulWidget>
    on State<T>, TickerProviderStateMixin<T> {
  late final AnimationController motion;
  bool get active;
  bool _played = false;

  @override
  void initState() {
    super.initState();
    motion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6500),
    );
    if (active) _playOnce();
  }

  @override
  void didUpdateWidget(covariant T oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (active) {
      if (!_played) _playOnce();
    } else {
      _played = false;
      motion.stop();
      motion.value = 1;
    }
  }

  void _playOnce() {
    _played = true;
    motion.forward(from: 0);
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  double span(double start, double end) =>
      Interval(start, end, curve: Curves.easeOutCubic)
          .transform(motion.value.clamp(0.0, 1.0));
}


class _IntroSlide extends StatefulWidget {
  final bool active;
  const _IntroSlide({required this.active});

  @override
  State<_IntroSlide> createState() => _IntroSlideState();
}

class _IntroSlideState extends State<_IntroSlide>
    with TickerProviderStateMixin<_IntroSlide>, _ActiveLoop<_IntroSlide> {
  late final AnimationController rally;
  bool _rallyPlayed = false;

  @override
  bool get active => widget.active;

  @override
  void initState() {
    super.initState();
    rally = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    if (active) _playRallyOnce();
  }

  @override
  void didUpdateWidget(covariant _IntroSlide oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (active) {
      _playRallyOnce();
    } else {
      _rallyPlayed = false;
      rally
        ..stop()
        ..value = 0;
    }
  }

  void _playRallyOnce() {
    if (_rallyPlayed) return;
    _rallyPlayed = true;
    rally.forward(from: 0);
  }

  @override
  void dispose() {
    rally.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([motion, rally]),
      builder: (context, _) {
        final lines = span(0.02, 0.22);
        final logo = span(0.22, 0.46);
        final title = span(0.38, 0.58);
        // One flight only — fade out as logo/title come in, then stay gone.
        final showShuttle = rally.isAnimating ||
            (rally.value > 0 && rally.value < 1.0);
        final shuttleOpacity =
            showShuttle ? (1.0 - logo).clamp(0.0, 1.0) : 0.0;
        return Stack(
          fit: StackFit.expand,
          children: [
            Opacity(
              opacity: 0.22 + lines * 0.18,
              child: const Image(
                image: AssetImage('assets/images/live_tournament_cover.webp'),
                fit: BoxFit.cover,
              ),
            ),
            if (shuttleOpacity > 0.01)
              Opacity(
                opacity: shuttleOpacity,
                child: CustomPaint(
                  painter: _NeonArcRallyPainter(t: rally.value),
                  child: const SizedBox.expand(),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 36, 24, 48),
              child: Column(
                children: [
                  const Spacer(flex: 2),
                  Opacity(
                    opacity: logo,
                    child: Transform.scale(
                      scale: 0.86 + logo * 0.14,
                      child: const BrandLogo(
                        onDark: true,
                        height: 64,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Opacity(
                    opacity: title,
                    child: const Text(
                      'Your Tournament. Our Platform.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 28,
                        letterSpacing: 0.2,
                        height: 1.15,
                      ),
                    ),
                  ),
                  const Spacer(flex: 3),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _JourneySlide extends StatefulWidget {
  final bool active;
  const _JourneySlide({required this.active});

  @override
  State<_JourneySlide> createState() => _JourneySlideState();
}

class _JourneySlideState extends State<_JourneySlide>
    with TickerProviderStateMixin<_JourneySlide>, _ActiveLoop<_JourneySlide> {
  static const _steps = [
    (Icons.add_box_outlined, 'Create', 'Host a tournament'),
    (Icons.how_to_reg_outlined, 'Register', 'Players join'),
    (Icons.account_tree_outlined, 'Draw', 'Fixtures appear'),
    (Icons.bolt_outlined, 'Live score', 'Every rally'),
    (Icons.emoji_events_outlined, 'Results', 'Winners shown'),
  ];

  @override
  bool get active => widget.active;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: motion,
      builder: (context, _) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 48),
          child: Column(
            children: [
              Opacity(
                opacity: span(0.0, 0.16),
                child: Text(
                  'How sports1 works',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 26,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Opacity(
                opacity: span(0.06, 0.2),
                child: Text(
                  'From draw to live scoring — one flow.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
              const Spacer(),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cards = [
                    for (var i = 0; i < _steps.length; i++)
                      _JourneyCard(
                        step: i + 1,
                        icon: _steps[i].$1,
                        title: _steps[i].$2,
                        caption: _steps[i].$3,
                        progress: span(0.14 + i * 0.1, 0.32 + i * 0.1),
                      ),
                  ];
                  if (constraints.maxWidth < 720) {
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < cards.length; i++) ...[
                            if (i > 0) const SizedBox(width: 10),
                            SizedBox(width: 168, child: cards[i]),
                          ],
                        ],
                      ),
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < cards.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(child: cards[i]),
                      ],
                    ],
                  );
                },
              ),
              const Spacer(),
            ],
          ),
        );
      },
    );
  }
}

class _JourneyCard extends StatelessWidget {
  final int step;
  final IconData icon;
  final String title;
  final String caption;
  final double progress;

  const _JourneyCard({
    required this.step,
    required this.icon,
    required this.title,
    required this.caption,
    required this.progress,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: progress,
      child: Transform.translate(
        offset: Offset(0, 18 * (1 - progress)),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
          decoration: BoxDecoration(
            color: AppColors.surface.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white24),
          ),
          child: Column(
            children: [
              _JourneyMock(step: step),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: AppColors.lime, size: 14),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      '$step  $title',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                caption,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontSize: 11.5,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JourneyMock extends StatelessWidget {
  final int step;
  const _JourneyMock({required this.step});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 88,
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xF0F8FAFC),
        borderRadius: BorderRadius.circular(10),
      ),
      child: switch (step) {
        1 => const _MockCreate(),
        2 => const _MockRegister(),
        3 => const _MockDraw(),
        4 => const _MockLive(),
        _ => const _MockResults(),
      },
    );
  }
}

class _MockCreate extends StatelessWidget {
  const _MockCreate();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'New tournament',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 10,
          ),
        ),
        const SizedBox(height: 6),
        Container(height: 8, width: 92, color: const Color(0xFFE2E8F0)),
        const SizedBox(height: 4),
        Container(height: 8, width: 64, color: const Color(0xFFE2E8F0)),
        const Spacer(),
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.court,
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Text(
              'Create',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 9,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MockRegister extends StatelessWidget {
  const _MockRegister();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _fakeRow('A. Sharma  ·  MS'),
        const SizedBox(height: 5),
        _fakeRow('R. Mehta  ·  MS'),
        const Spacer(),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.ink,
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Text(
            'Register',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 9,
            ),
          ),
        ),
      ],
    );
  }

  Widget _fakeRow(String label) {
    return Row(
      children: [
        const CircleAvatar(radius: 7, backgroundColor: Color(0xFFCBD5E1)),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 9,
          ),
        ),
      ],
    );
  }
}

class _MockDraw extends StatelessWidget {
  const _MockDraw();

  @override
  Widget build(BuildContext context) {
    Widget seed(String name) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Text(
            name,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 8,
            ),
          ),
        );
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: seed('Sharma')),
            const Icon(Icons.chevron_right, size: 12, color: Color(0xFF94A3B8)),
            seed('Final'),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: seed('Mehta')),
            const Icon(Icons.chevron_right, size: 12, color: Color(0xFF94A3B8)),
            seed('Final'),
          ],
        ),
      ],
    );
  }
}

class _MockLive extends StatelessWidget {
  const _MockLive();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            LiveBadge(label: 'LIVE  MS', fontSize: 8),
          ],
        ),
        Spacer(),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            Text(
              '11',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w900,
                fontSize: 22,
              ),
            ),
            Text(
              '–',
              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 16),
            ),
            Text(
              '9',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w900,
                fontSize: 22,
              ),
            ),
          ],
        ),
        Spacer(),
      ],
    );
  }
}

class _MockResults extends StatelessWidget {
  const _MockResults();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(Icons.emoji_events, color: Color(0xFFF59E0B), size: 22),
        SizedBox(height: 4),
        Text(
          'Champion',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w700,
            fontSize: 8,
          ),
        ),
        Text(
          'A. Sharma',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w900,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

class _ScoringSlide extends StatefulWidget {
  final bool active;
  const _ScoringSlide({required this.active});

  @override
  State<_ScoringSlide> createState() => _ScoringSlideState();
}

class _ScoringSlideState extends State<_ScoringSlide>
    with TickerProviderStateMixin<_ScoringSlide>, _ActiveLoop<_ScoringSlide> {
  @override
  bool get active => widget.active;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: motion,
      builder: (context, _) {
        final shown = span(0.08, 0.28);
        final point = span(0.42, 0.58);
        final aScore = point > 0.55 ? 12 : 11;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 48),
          child: Column(
            children: [
              Opacity(
                opacity: span(0.0, 0.18),
                child: const Text(
                  'Every Rally. Live.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 26,
                  ),
                ),
              ),
              const Spacer(),
              Opacity(
                opacity: shown,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: AspectRatio(
                    aspectRatio: 1.7,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.28),
                            blurRadius: 22,
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          const Image(
                            image: AssetImage(
                              'assets/images/live_tournament_cover.webp',
                            ),
                            fit: BoxFit.cover,
                          ),
                          const ColoredBox(color: Color(0x66000000)),
                          Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              children: [
                                const Align(
                                  alignment: Alignment.topLeft,
                                  child: _LiveBadge(),
                                ),
                                const Spacer(),
                                Row(
                                  children: [
                                    Expanded(
                                      child: _CourtPlayer(
                                        name: 'A. Sharma',
                                        score: aScore,
                                        serving: point < 0.7,
                                        highlight: point > 0.2,
                                      ),
                                    ),
                                    const Padding(
                                      padding:
                                          EdgeInsets.symmetric(horizontal: 8),
                                      child: Text(
                                        'NET',
                                        style: TextStyle(
                                          color: Colors.white54,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 10,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ),
                                    const Expanded(
                                      child: _CourtPlayer(
                                        name: 'R. Mehta',
                                        score: 9,
                                        serving: false,
                                        receive: true,
                                      ),
                                    ),
                                  ],
                                ),
                                const Spacer(),
                                if (point > 0.15)
                                  Opacity(
                                    opacity: (1 - (point - 0.15).clamp(0, 0.7)),
                                    child: const Text(
                                      '+1',
                                      style: TextStyle(
                                        color: Color(0xFFD9F99D),
                                        fontWeight: FontWeight.w900,
                                        fontSize: 28,
                                      ),
                                    ),
                                  )
                                else
                                  const SizedBox(height: 28),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const Spacer(),
            ],
          ),
        );
      },
    );
  }
}

class _CourtPlayer extends StatelessWidget {
  final String name;
  final int score;
  final bool serving;
  final bool receive;
  final bool highlight;

  const _CourtPlayer({
    required this.name,
    required this.score,
    required this.serving,
    this.receive = false,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (serving)
          const Padding(
            padding: EdgeInsets.only(bottom: 4),
            child: SizedBox(
              width: 16,
              height: 16,
              child: CustomPaint(painter: _ShuttlePainter()),
            ),
          )
        else if (receive)
          Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'RECEIVE',
              style: TextStyle(
                color: Color(0xFF111111),
                fontWeight: FontWeight.w900,
                fontSize: 8,
              ),
            ),
          )
        else
          const SizedBox(height: 20),
        Text(
          name,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '$score',
          style: TextStyle(
            color: highlight ? const Color(0xFFD9F99D) : Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 36,
            height: 1,
          ),
        ),
      ],
    );
  }
}

class _DiscoverSlide extends StatefulWidget {
  final bool active;
  const _DiscoverSlide({required this.active});

  @override
  State<_DiscoverSlide> createState() => _DiscoverSlideState();
}

class _DiscoverSlideState extends State<_DiscoverSlide>
    with TickerProviderStateMixin<_DiscoverSlide>, _ActiveLoop<_DiscoverSlide> {
  static const _cards = [
    ('Pune Summer Smash', 'Pune  ·  12 Oct', 'Free  ·  MS / MD', '48 players'),
    (
      'Hyderabad Open',
      'Hyderabad  ·  19 Oct',
      '₹400  ·  WS / WD',
      '32 players'
    ),
    ('Chennai Court League', 'Chennai  ·  26 Oct', '₹250  ·  XD', '24 players'),
  ];

  @override
  bool get active => widget.active;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: motion,
      builder: (context, _) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 48),
          child: Column(
            children: [
              Opacity(
                opacity: span(0.0, 0.16),
                child: const Text(
                  'Find Your Next Tournament.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 26,
                  ),
                ),
              ),
              const Spacer(),
              LayoutBuilder(
                builder: (context, constraints) {
                  final board =
                      constraints.maxWidth < 760 ? 760.0 : constraints.maxWidth;
                  return FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topCenter,
                    child: SizedBox(
                      width: board,
                      child: Row(
                        children: [
                          for (var i = 0; i < _cards.length; i++) ...[
                            if (i > 0) const SizedBox(width: 12),
                            Expanded(
                              child: _DiscoverCard(
                                title: _cards[i].$1,
                                meta: _cards[i].$2,
                                extra: _cards[i].$3,
                                players: _cards[i].$4,
                                progress:
                                    span(0.14 + i * 0.12, 0.34 + i * 0.12),
                                wooden: i.isOdd,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
              const Spacer(),
            ],
          ),
        );
      },
    );
  }
}

class _DiscoverCard extends StatelessWidget {
  final String title;
  final String meta;
  final String extra;
  final String players;
  final double progress;
  final bool wooden;

  const _DiscoverCard({
    required this.title,
    required this.meta,
    required this.extra,
    required this.players,
    required this.progress,
    required this.wooden,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: progress,
      child: Transform.translate(
        offset: Offset(28 * (1 - progress), 0),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 168,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image(
                  image: AssetImage(
                    wooden
                        ? 'assets/images/live_tournament_cover_wood.webp'
                        : 'assets/images/live_tournament_cover.webp',
                  ),
                  fit: BoxFit.cover,
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x33000000), Color(0xCC000000)],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'REGISTER',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w900,
                            fontSize: 9,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        meta,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.88),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '$extra  ·  $players',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.75),
                          fontSize: 11.5,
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
    );
  }
}

class _CommunitySlide extends StatefulWidget {
  final bool active;
  const _CommunitySlide({required this.active});

  @override
  State<_CommunitySlide> createState() => _CommunitySlideState();
}

class _CommunitySlideState extends State<_CommunitySlide>
    with
        TickerProviderStateMixin<_CommunitySlide>,
        _ActiveLoop<_CommunitySlide> {
  static const _nodes = [
    (Icons.groups_outlined, 'Players'),
    (Icons.emoji_events_outlined, 'Organizers'),
    (Icons.sports, 'Referees'),
    (Icons.bolt_outlined, 'Live scores'),
    (Icons.leaderboard_outlined, 'Leaderboards'),
    (Icons.notifications_outlined, 'Updates'),
  ];

  @override
  bool get active => widget.active;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: motion,
      builder: (context, _) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 48),
          child: Column(
            children: [
              Opacity(
                opacity: span(0.0, 0.16),
                child: const Text(
                  'Everything Your Tournament Needs.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 26,
                  ),
                ),
              ),
              const Spacer(),
              Opacity(
                opacity: span(0.12, 0.3),
                child: const BrandLogo(onDark: true, height: 56),
              ),
              const SizedBox(height: 22),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (var i = 0; i < _nodes.length; i++)
                    Opacity(
                      opacity: span(0.2 + i * 0.07, 0.38 + i * 0.07),
                      child: Transform.translate(
                        offset: Offset(
                          0,
                          10 * (1 - span(0.2 + i * 0.07, 0.38 + i * 0.07)),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(_nodes[i].$1,
                                  color: AppColors.lime, size: 16),
                              const SizedBox(width: 6),
                              Text(
                                _nodes[i].$2,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const Spacer(),
            ],
          ),
        );
      },
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) {
    return const LiveBadge(label: 'LIVE', small: true);
  }
}

/// Looping neon arc: Bézier flight path, lime→teal trail, cork bloom, smash flash.
class _NeonArcRallyPainter extends CustomPainter {
  final double t;

  const _NeonArcRallyPainter({required this.t});

  static Offset _cubic(Offset p0, Offset p1, Offset p2, Offset p3, double u) {
    final o = 1 - u;
    return p0 * (o * o * o) +
        p1 * (3 * o * o * u) +
        p2 * (3 * o * u * u) +
        p3 * (u * u * u);
  }

  static Offset _cubicDeriv(
      Offset p0, Offset p1, Offset p2, Offset p3, double u) {
    final o = 1 - u;
    return (p1 - p0) * (3 * o * o) +
        (p2 - p1) * (6 * o * u) +
        (p3 - p2) * (3 * u * u);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final p0 = Offset(w * -0.04, h * 0.78);
    final p1 = Offset(w * 0.22, h * 0.08);
    final p2 = Offset(w * 0.58, h * 0.12);
    final p3 = Offset(w * 1.06, h * 0.52);

    final progress = Curves.easeInOut.transform(t.clamp(0.0, 1.0));
    final tip = _cubic(p0, p1, p2, p3, progress);
    final vel = _cubicDeriv(p0, p1, p2, p3, progress);
    final angle = math.atan2(vel.dy, vel.dx) + math.pi / 2;

    // Soft ghost of the full arc.
    final ghost = Path()
      ..moveTo(p0.dx, p0.dy)
      ..cubicTo(p1.dx, p1.dy, p2.dx, p2.dy, p3.dx, p3.dy);
    canvas.drawPath(
      ghost,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = AppColors.court.withValues(alpha: 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );

    // Fading trail behind the shuttle (~18% of path).
    const trailLen = 0.18;
    final trailStart = (progress - trailLen).clamp(0.0, 1.0);
    final trailPath = Path();
    const steps = 28;
    for (var i = 0; i <= steps; i++) {
      final u = trailStart + (progress - trailStart) * (i / steps);
      final pt = _cubic(p0, p1, p2, p3, u);
      if (i == 0) {
        trailPath.moveTo(pt.dx, pt.dy);
      } else {
        trailPath.lineTo(pt.dx, pt.dy);
      }
    }
    final trailShader = ui.Gradient.linear(
      _cubic(p0, p1, p2, p3, trailStart),
      tip,
      [
        AppColors.lime.withValues(alpha: 0.0),
        AppColors.lime.withValues(alpha: 0.55),
        AppColors.court.withValues(alpha: 0.9),
      ],
      const [0.0, 0.45, 1.0],
    );
    canvas.drawPath(
      trailPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.5
        ..strokeCap = StrokeCap.round
        ..shader = trailShader
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      trailPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..shader = trailShader,
    );

    // Smash flash near brand center.
    final flash = _flashIntensity(progress);
    if (flash > 0) {
      final flashCenter = _cubic(p0, p1, p2, p3, 0.52);
      final r = 28.0 + flash * 42.0;
      canvas.drawCircle(
        flashCenter,
        r,
        Paint()
          ..shader = ui.Gradient.radial(
            flashCenter,
            r,
            [
              Colors.white.withValues(alpha: 0.55 * flash),
              AppColors.lime.withValues(alpha: 0.35 * flash),
              AppColors.court.withValues(alpha: 0.0),
            ],
            const [0.0, 0.35, 1.0],
          ),
      );
    }

    // Cork bloom + shuttle oriented to path tangent.
    const shuttleSize = 52.0;
    canvas.drawCircle(
      tip,
      22,
      Paint()
        ..shader = ui.Gradient.radial(
          tip,
          22,
          [
            AppColors.court.withValues(alpha: 0.55),
            AppColors.lime.withValues(alpha: 0.12),
            AppColors.court.withValues(alpha: 0.0),
          ],
          const [0.0, 0.45, 1.0],
        ),
    );

    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.rotate(angle);
    canvas.translate(-shuttleSize / 2, -shuttleSize / 2);
    const _ShuttlePainter().paint(canvas, const Size(shuttleSize, shuttleSize));
    canvas.restore();
  }

  static double _flashIntensity(double progress) {
    // Pulse in the window where the arc crosses the logo (~0.48–0.58).
    const peak = 0.52;
    const half = 0.055;
    final d = (progress - peak).abs();
    if (d >= half) return 0;
    return (1 - d / half) * (1 - d / half);
  }

  @override
  bool shouldRepaint(covariant _NeonArcRallyPainter oldDelegate) =>
      oldDelegate.t != t;
}

class _ShuttlePainter extends CustomPainter {
  const _ShuttlePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cork = Paint()..color = const Color(0xFFE2E8F0);
    final corkRim = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.04;
    final feather = Paint()
      ..color = const Color(0xFFD9F99D)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (size.width * 0.05).clamp(1.2, 2.4)
      ..strokeCap = StrokeCap.round;
    final cx = size.width / 2;
    final corkR = size.width * 0.16;
    final corkC = Offset(cx, size.height * 0.72);
    canvas.drawCircle(corkC, corkR, cork);
    canvas.drawCircle(corkC, corkR, corkRim);
    final base = Offset(cx, size.height * 0.55);
    for (final dx in [-0.32, -0.12, 0.12, 0.32]) {
      canvas.drawLine(
        base,
        Offset(cx + size.width * dx, size.height * 0.12),
        feather,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
