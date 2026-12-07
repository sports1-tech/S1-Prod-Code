import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

/// Scroll-driven Host tour: sticky chapter pills, full-viewport split
/// bands, product frame on one side and copy on the other — matching
/// the motion of the organiser-software walkthrough.
class HostTour extends StatefulWidget {
  final VoidCallback onWhatsApp;
  final VoidCallback onCall;
  final VoidCallback onGmail;

  const HostTour({
    super.key,
    required this.onWhatsApp,
    required this.onCall,
    required this.onGmail,
  });

  @override
  State<HostTour> createState() => _HostTourState();
}

const _bg = Color(0xFFFFFFFF);
const _bgSoft = Color(0xFFF3F7FB);
const _brand = Color(0xFF07518A);
const _ink = Color(0xFF0C2340);
const _muted = Color(0xFF4C6F8C);
const _line = Color(0xFFD6E2EE);
const _pillsH = 72.0;

class _Step {
  final String chapter;
  final String kicker;
  final String title;
  final String body;
  final List<String> bullets;
  final String image;

  const _Step({
    required this.chapter,
    required this.kicker,
    required this.title,
    required this.body,
    required this.bullets,
    required this.image,
  });
}

class _HostTourState extends State<HostTour> {
  final _scroll = ScrollController();
  int _chapter = 0;
  double _progress = 0;
  bool _snapping = false;

  static const _chapters = [
    'Set up',
    'Entries',
    'Plan',
    'Game day',
  ];

  late final List<_Step> _steps;

  @override
  void initState() {
    super.initState();
    _steps = _buildSteps();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  int _chapterOf(int step) {
    final c = _steps[step.clamp(0, _steps.length - 1)].chapter;
    return _chapters.indexOf(c).clamp(0, _chapters.length - 1);
  }

  int _firstStepOf(String chapter) {
    final i = _steps.indexWhere((s) => s.chapter == chapter);
    return i < 0 ? 0 : i;
  }

  void _onScroll() {
    if (!_scroll.hasClients || _snapping) return;
    final h = _bandHeight(context);
    if (h <= 0) return;
    final max = _scroll.position.maxScrollExtent;
    final p = max <= 0 ? 0.0 : (_scroll.offset / max).clamp(0.0, 1.0);
    final i = (_scroll.offset / h).round().clamp(0, _steps.length - 1);
    final ch = _chapterOf(i);
    if (ch != _chapter || (p - _progress).abs() > 0.01) {
      setState(() {
        _chapter = ch;
        _progress = p;
      });
    }
  }

  double _bandHeight(BuildContext context) {
    final view = MediaQuery.sizeOf(context).height;
    // Navbar is outside this pane (~86). Leave the pills and a little air.
    return (view - 86 - _pillsH).clamp(520.0, 900.0);
  }

  void _goChapter(int i) {
    final step = _firstStepOf(_chapters[i]);
    final h = _bandHeight(context);
    setState(() => _chapter = i);
    _scroll.animateTo(
      step * h,
      duration: const Duration(milliseconds: 720),
      curve: Curves.easeInOutCubic,
    );
  }

  void _snap() {
    if (!_scroll.hasClients) return;
    final h = _bandHeight(context);
    final max = _scroll.position.maxScrollExtent;
    // Don't snap the closing CTA onto a step band.
    if (_scroll.offset > h * _steps.length - 80) return;
    final i = (_scroll.offset / h).round().clamp(0, _steps.length - 1);
    final target = (i * h).clamp(0.0, max);
    if ((_scroll.offset - target).abs() < 12) return;
    _snapping = true;
    _scroll
        .animateTo(
          target,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
        )
        .whenComplete(() => _snapping = false);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 800;
        final h = _bandHeight(context);
        return ColoredBox(
          color: _bg,
      child: NotificationListener<ScrollEndNotification>(
        onNotification: (n) {
          if (n.depth == 0) _snap();
          return false;
        },
        child: CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverPersistentHeader(
              pinned: true,
              delegate: _PillsDelegate(
                chapters: _chapters,
                active: _chapter,
                onTap: _goChapter,
                progress: _progress,
                onWhatsApp: widget.onWhatsApp,
                onCall: widget.onCall,
                onGmail: widget.onGmail,
              ),
            ),
            for (var i = 0; i < _steps.length; i++)
              SliverToBoxAdapter(
                child: _Band(
                  height: h,
                  wide: wide,
                  index: i,
                  step: _steps[i],
                  imageRight: i.isEven,
                ),
              ),
            const SliverToBoxAdapter(child: _Close()),
          ],
        ),
      ),
        );
      },
    );
  }
}

class _PillsDelegate extends SliverPersistentHeaderDelegate {
  final List<String> chapters;
  final int active;
  final ValueChanged<int> onTap;
  final double progress;
  final VoidCallback onWhatsApp;
  final VoidCallback onCall;
  final VoidCallback onGmail;

  _PillsDelegate({
    required this.chapters,
    required this.active,
    required this.onTap,
    required this.progress,
    required this.onWhatsApp,
    required this.onCall,
    required this.onGmail,
  });

  @override
  double get minExtent => _pillsH;
  @override
  double get maxExtent => _pillsH;

  @override
  bool shouldRebuild(covariant _PillsDelegate old) =>
      old.active != active || (old.progress - progress).abs() > 0.01;

  @override
  Widget build(context, shrinkOffset, overlapsContent) {
    return ColoredBox(
      color: _bg,
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
                    itemCount: chapters.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final on = i == active;
                      return GestureDetector(
                        onTap: () => onTap(i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: on ? _brand : Colors.white,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: on ? _brand : _line,
                            ),
                          ),
                          child: Text(
                            chapters[i],
                            style: TextStyle(
                              color: on ? Colors.white : _ink,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: _ContactButtons(
                    onWhatsApp: onWhatsApp,
                    onCall: onCall,
                    onGmail: onGmail,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 3,
            child: Stack(
              children: [
                const ColoredBox(
                  color: _line,
                  child: SizedBox.expand(),
                ),
                FractionallySizedBox(
                  widthFactor: progress.clamp(0.04, 1),
                  child: const ColoredBox(color: _brand),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Band extends StatelessWidget {
  final double height;
  final bool wide;
  final int index;
  final _Step step;
  final bool imageRight;

  const _Band({
    required this.height,
    required this.wide,
    required this.index,
    required this.step,
    required this.imageRight,
  });

  @override
  Widget build(BuildContext context) {
    final copy = _Copy(step: step, index: index);
    final frame = _ProductFrame(asset: step.image);
    final band = index.isEven ? _bg : _bgSoft;
    if (!wide) {
      return ColoredBox(
        color: band,
        child: SizedBox(
          height: height,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: height * 0.42, child: frame),
                const SizedBox(height: 16),
                Expanded(child: copy),
              ],
            ),
          ),
        ),
      );
    }
    final left = imageRight ? copy : frame;
    final right = imageRight ? frame : copy;
    return ColoredBox(
      color: band,
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(36, 28, 36, 36),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: left),
              const SizedBox(width: 36),
              Expanded(child: right),
            ],
          ),
        ),
      ),
    );
  }
}

class _Copy extends StatelessWidget {
  final _Step step;
  final int index;
  const _Copy({required this.step, required this.index});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'STEP ${index + 1}  ·  ${step.kicker}',
              style: const TextStyle(
                color: _brand,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.6,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              step.title,
              style: TextStyle(
                color: _ink,
                fontSize: MediaQuery.sizeOf(context).width >= 800 ? 42 : 28,
                height: 1.05,
                fontWeight: FontWeight.w900,
                letterSpacing: -1.2,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              step.body,
              style: const TextStyle(
                color: _muted,
                fontSize: 15.5,
                height: 1.5,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 18),
            for (final b in step.bullets)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      margin: const EdgeInsets.only(top: 1),
                      decoration: const BoxDecoration(
                        color: _brand,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        b,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 14.5,
                          height: 1.4,
                          fontWeight: FontWeight.w600,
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
    );
  }
}

class _ProductFrame extends StatelessWidget {
  final String asset;
  const _ProductFrame({required this.asset});

  @override
  Widget build(BuildContext context) {
    // Every host screenshot is 16:9. The frame always uses that ratio so
    // none of the steps render a taller or wider picture than the others.
    return Center(
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _line),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: Image.asset(
              asset,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              filterQuality: FilterQuality.medium,
              cacheWidth: 1280,
            ),
          ),
        ),
      ),
    );
  }
}

class _ContactButtons extends StatelessWidget {
  final VoidCallback onWhatsApp;
  final VoidCallback onCall;
  final VoidCallback onGmail;

  const _ContactButtons({
    required this.onWhatsApp,
    required this.onCall,
    required this.onGmail,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FilledButton.icon(
          onPressed: onWhatsApp,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF25D366),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            minimumSize: const Size(0, 36),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: const StadiumBorder(),
          ),
          icon: const FaIcon(FontAwesomeIcons.whatsapp, size: 16),
          label: const Text(
            'WhatsApp',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          ),
        ),
        const SizedBox(width: 6),
        FilledButton.icon(
          onPressed: onCall,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF07518A),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            minimumSize: const Size(0, 36),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: const StadiumBorder(),
          ),
          icon: const Icon(Icons.call, size: 16),
          label: const Text(
            'Call',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          ),
        ),
        const SizedBox(width: 6),
        FilledButton.icon(
          onPressed: onGmail,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFEA4335),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            minimumSize: const Size(0, 36),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: const StadiumBorder(),
          ),
          icon: const Icon(Icons.mail, size: 16),
          label: const Text(
            'Gmail',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          ),
        ),
      ],
    );
  }
}

class _Close extends StatelessWidget {
  const _Close();

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 800;
    return ColoredBox(
      color: _bgSoft,
      child: Padding(
      padding: EdgeInsets.fromLTRB(wide ? 48 : 20, 28, wide ? 48 : 20, 56),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'NEXT',
            style: TextStyle(
              color: _brand,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Want to run this\nwith your tournament?',
            style: TextStyle(
              color: _ink,
              fontSize: wide ? 36 : 28,
              height: 1.1,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: const Text(
              'Tell us the sport, the dates and the venue. We set it up with you. Message or call from the top of this page.',
              style: TextStyle(color: _muted, height: 1.5, fontSize: 15),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

List<_Step> _buildSteps() => [
      _Step(
        chapter: 'Set up',
        kicker: 'SET UP',
        title: 'Tournament Overview',
        body:
            'Tournaments, entries and live courts sit on one desk. Open an event, add another, or put the spectator screen on in the hall.',
        bullets: const [
          'Hosted, live and upcoming in one view',
          'Latest entries as players register',
          'A live screen for the venue',
        ],
        image: 'assets/images/host/host_dashboard.png',
      ),
      _Step(
        chapter: 'Set up',
        kicker: 'SET UP',
        title: 'Tournament Details',
        body:
            'Each event shows its format and dates before you open it. Knockout, league, round robin, or groups then knockout.',
        bullets: const [
          'Format and dates on the event card',
          'Create a tournament from the list',
          'Manage it when you are ready',
        ],
        image: 'assets/images/host/host_tournaments.png',
      ),
      _Step(
        chapter: 'Entries',
        kicker: 'ENTRIES',
        title: 'Player Registration',
        body:
            'Everyone who entered is on one list, grouped by category. On the day, mark each player present or absent.',
        bullets: const [
          'Search by player or category',
          'Present and absent for the whole entry',
          'The list the desk works from',
        ],
        image: 'assets/images/host/host_attendance.png',
      ),
      _Step(
        chapter: 'Entries',
        kicker: 'ENTRIES',
        title: 'Secure Payment',
        body:
            'Entry fees collect online. See what has been paid, what is still waiting, and the fee for each place.',
        bullets: const [
          'Collected and awaiting in one summary',
          'Each confirmed payment with the amount',
          'A CSV of the field',
        ],
        image: 'assets/images/host/host_entries.png',
      ),
      _Step(
        chapter: 'Entries',
        kicker: 'ENTRIES',
        title: 'Registration Confirmation',
        body:
            'A paid entry is marked confirmed. Download the names when the field is closed and you are ready to draw.',
        bullets: const [
          'Confirmed names with a tick',
          'Pending entries stay separate',
          'The same list players are in',
        ],
        image: 'assets/images/host/host_entries.png',
      ),
      _Step(
        chapter: 'Plan',
        kicker: 'PLAN',
        title: 'Draws & Standings',
        body:
            'The knockout runs from the first round to the final. Edit a match until play starts. Players see the same bracket.',
        bullets: const [
          'Round by round to the champion',
          'Edit the bracket before play',
          'The public page shows the draw',
        ],
        image: 'assets/images/host/host_draw.png',
      ),
      _Step(
        chapter: 'Game day',
        kicker: 'GAME DAY',
        title: 'Tournament Matches',
        body:
            'Every match is on a court with the score. Open one to score. Phones and the spectator screen follow along.',
        bullets: const [
          'Courts, times and who is playing',
          'Live board on every phone',
          'A spectator screen for the venue',
        ],
        image: 'assets/images/host/host_scoring.png',
      ),
      _Step(
        chapter: 'Game day',
        kicker: 'GAME DAY',
        title: 'Umpire Roster',
        body:
            'Add the referees, or generate them, then allot the matches still to come. Station someone on a court when that court should keep the same umpire.',
        bullets: const [
          'Add or randomly generate umpires',
          'Assign a court when you want one',
          'Two names on the roster, ready to allot',
        ],
        image: 'assets/images/host/host_umpires.png',
      ),
    ];
