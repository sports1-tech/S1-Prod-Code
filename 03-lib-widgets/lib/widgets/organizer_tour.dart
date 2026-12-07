import 'dart:async';

import 'package:flutter/material.dart';

import '../sync/session_store.dart';
import '../theme/app_theme.dart';
import 'live_ui.dart';

const _tourKey = 'organizer_tour_v5';

/// Marks a real control on the organiser screen so the tour can highlight it.
class TourAnchor extends StatelessWidget {
  final String id;
  final Widget child;

  const TourAnchor({super.key, required this.id, required this.child});

  static final _keys = <String, GlobalKey>{};

  static GlobalKey? keyFor(String id) => _keys[id];

  @override
  Widget build(BuildContext context) {
    final key = _keys.putIfAbsent(id, GlobalKey.new);
    return KeyedSubtree(key: key, child: child);
  }
}

class _Lesson {
  final String title;
  final String body;
  final Widget Function(double appear) scene;

  const _Lesson(this.title, this.body, this.scene);
}

final _lessons = <_Lesson>[
  _Lesson(
    'Your host menu',
    'This is your home as a host. The menu on the left (the tabs at the top on a phone) has four places. Dashboard shows your numbers. Tournaments lists every event you host. Registrations shows who signed up. Spectator screen puts live scores on a big TV.',
    (appear) => _MenuScene(appear: appear),
  ),
  _Lesson(
    'Four numbers at the top',
    'Total tournaments counts everything you have hosted. Completed are the finished ones. Live now are being played right now. Upcoming are drafts and events still to start. Tap any card to open that list.',
    (appear) => _KpiScene(appear: appear),
  ),
  _Lesson(
    'Add a tournament',
    'Tap Add tournament and type the name, the venue and the dates. You can also pick a ready format under "Start from a format", or tap "Create a demo tournament" to practise first.',
    (appear) => _FormScene(appear: appear),
  ),
  _Lesson(
    'Events and entry fee',
    "Turn on the events you will run, like Men's Singles or Mixed Doubles. Type the fee each player pays, or keep it at zero for a free event. Tap Publish and players can find it and register.",
    (appear) => _EventsFeeScene(appear: appear),
  ),
  _Lesson(
    'Entries this week',
    'Each bar is one day of this week. A taller bar means more players joined that day. Tap a bar to see the exact number. A striped grey bar is a quiet day. The Tournament mix ring further down shows finished, live and upcoming events. Tap a colour to see its share.',
    (appear) => _WeekScene(appear: appear),
  ),
  _Lesson(
    'Up next and the countdown',
    'Up next shows your next event with a button to open it. The dark Time live card shows how long your live tournament has been running. Tap Open desk to manage it.',
    (appear) => _UpNextScene(appear: appear),
  ),
  _Lesson(
    'Players and payments',
    'Latest entries shows the newest players. Confirmed means the entry is paid and final. Pending means the player still has to pay. Tap All entries, or the Registrations tab (Entries on a phone), to see everyone.',
    (appear) => _EntriesScene(appear: appear),
  ),
  _Lesson(
    'Inside one tournament',
    'Tap any tournament to open its desk. Next steps shows check marks for what is done. Use Next at the bottom of each step to move 1/5 → 2/5 and so on. The desk also holds Player Management, Court timetable, and Umpires and scoring system.',
    (appear) => _ChecklistScene(appear: appear),
  ),
  _Lesson(
    'Make the draw',
    'When entries close, open Draw & fixtures and generate the draw. sports1 places players into matches for you, from the first round all the way to the final.',
    (appear) => _DrawScene(appear: appear),
  ),
  _Lesson(
    'Score live on every screen',
    'Open Matches & scoring and tap Start & open scoreboard. Tap a side to add a point. Every phone and the Live screen on the hall TV update together. When the last match ends, tap Complete tournament.',
    (appear) => _ScoreScene(appear: appear),
  ),
];

bool _tourOpen = false;

/// Slow first-time walkthrough. The organiser taps Next; nothing advances alone.
Future<void> showOrganizerTour(
  BuildContext context, {
  bool markSeen = true,
}) {
  if (_tourOpen) return Future.value();
  if (!context.mounted) return Future.value();
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return Future.value();

  _tourOpen = true;
  final completer = Completer<void>();
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => _GuideTour(
      markSeen: markSeen,
      onClose: () {
        if (entry.mounted) entry.remove();
        _tourOpen = false;
        if (!completer.isCompleted) completer.complete();
      },
    ),
  );
  overlay.insert(entry);
  return completer.future;
}

/// Shows the tour the first time this browser opens Organiser.
class OrganizerTourLauncher extends StatefulWidget {
  const OrganizerTourLauncher({super.key});

  @override
  State<OrganizerTourLauncher> createState() => _OrganizerTourLauncherState();
}

class _OrganizerTourLauncherState extends State<OrganizerTourLauncher> {
  @override
  void initState() {
    super.initState();
    if (SessionStore.read(_tourKey) == 'done') return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showOrganizerTour(context);
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _GuideTour extends StatefulWidget {
  final bool markSeen;
  final VoidCallback onClose;

  const _GuideTour({required this.markSeen, required this.onClose});

  @override
  State<_GuideTour> createState() => _GuideTourState();
}

class _GuideTourState extends State<_GuideTour>
    with SingleTickerProviderStateMixin {
  int _index = 0;
  late final AnimationController _play = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );

  @override
  void initState() {
    super.initState();
    _play.forward();
  }

  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  void _close() {
    if (widget.markSeen) SessionStore.write(_tourKey, 'done');
    widget.onClose();
  }

  void _go(int next) {
    if (next < 0 || next >= _lessons.length) {
      _close();
      return;
    }
    setState(() => _index = next);
    _play.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final lesson = _lessons[_index];
    final last = _index == _lessons.length - 1;
    final size = MediaQuery.sizeOf(context);
    final sceneHeight = (size.height * 0.34).clamp(230.0, 300.0);
    final wide = size.width >= 560;

    return Material(
      color: const Color(0xCC071510),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF10241F),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.28),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    wide ? 22 : 16,
                    8,
                    wide ? 22 : 16,
                    16,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            '${_index + 1} / ${_lessons.length}',
                            style: TextStyle(
                              color: AppColors.lime,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Row(
                              children: [
                                for (var i = 0; i < _lessons.length; i++)
                                  Expanded(
                                    child: Container(
                                      height: 4,
                                      margin: const EdgeInsets.symmetric(
                                          horizontal: 1.5),
                                      decoration: BoxDecoration(
                                        color: i <= _index
                                            ? AppColors.lime
                                            : Colors.white12,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          TextButton(
                            onPressed: _close,
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white70,
                            ),
                            child: const Text(
                              'Skip',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        lesson.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        lesson.body,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.82),
                          height: 1.4,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          height: 3,
                          child: AnimatedBuilder(
                            animation: _play,
                            builder: (context, _) => LinearProgressIndicator(
                              value: _play.value,
                              backgroundColor: Colors.white12,
                              color: AppColors.lime,
                              minHeight: 3,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: sceneHeight,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: FittedBox(
                              child: SizedBox(
                                width: 340,
                                height: 250,
                                child: AnimatedBuilder(
                                  animation: _play,
                                  builder: (context, _) =>
                                      lesson.scene(_play.value),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Each step plays slowly. Tap Next when you are ready.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (_index > 0)
                            TextButton(
                              onPressed: () => _go(_index - 1),
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white70,
                              ),
                              child: const Text(
                                'Back',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                          const Spacer(),
                          FilledButton(
                            onPressed: () => _go(_index + 1),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: const Color(0xFF0F1A16),
                            ),
                            child: Text(
                              last ? 'Done' : 'Next',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _forest = Color(0xFF1B4332);
const _forestDeep = Color(0xFF0E2A22);
const _leaf = Color(0xFF2D6A4F);
const _mint = Color(0xFF74C69D);
Color get _pale => AppColors.pick(const Color(0xFFE7F6EE), const Color(0xFF173A2C));
Color get _line => AppColors.pick(const Color(0xFFE6EBE8), AppColors.divider);
Color get _ink => AppColors.pick(const Color(0xFF14241C), AppColors.textPrimary);
Color get _muted => AppColors.pick(const Color(0xFF6B7280), AppColors.textSecondary);
const _amber = Color(0xFFF4B942);
Color get _hatch => AppColors.pick(const Color(0xFFD5DDD8), const Color(0xFF2A3A33));

const _slow = Duration(milliseconds: 600);

String _typed(String text, double appear, double start, double end) {
  if (appear <= start) return '';
  final t = ((appear - start) / (end - start)).clamp(0.0, 1.0);
  final count = (text.length * t).ceil().clamp(0, text.length);
  return text.substring(0, count);
}

int _step(double appear, int count, {double start = 0.05, double end = 0.9}) {
  final t = ((appear - start) / (end - start)).clamp(0.0, 0.999);
  return (t * count).floor();
}

class _Scene extends StatelessWidget {
  final String title;
  final String? note;
  final Widget child;

  const _Scene({required this.title, this.note, required this.child});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                maxLines: 1,
                style: TextStyle(
                  color: _ink,
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  note ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(color: _muted, fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _MenuScene extends StatelessWidget {
  final double appear;
  const _MenuScene({required this.appear});

  static const _items = [
    (Icons.home_outlined, 'Dashboard', 'Your numbers'),
    (Icons.emoji_events_outlined, 'Tournaments', 'All your events'),
    (Icons.people_outline, 'Registrations', 'Who signed up'),
    (Icons.tv_outlined, 'Spectator screen', 'Scores on a TV'),
  ];

  @override
  Widget build(BuildContext context) {
    final active = _step(appear, _items.length);
    return _Scene(
      title: 'Host menu',
      child: Column(
        children: [
          for (var i = 0; i < _items.length; i++)
            Expanded(
              child: AnimatedContainer(
                duration: _slow,
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: i == active ? _pale : AppColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: i == active ? _mint : _line),
                ),
                child: Row(
                  children: [
                    Icon(_items[i].$1,
                        size: 18, color: i == active ? _forest : _muted),
                    const SizedBox(width: 10),
                    Text(
                      _items[i].$2,
                      maxLines: 1,
                      style: TextStyle(
                        color: i == active ? _forest : _ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AnimatedOpacity(
                        duration: _slow,
                        opacity: i == active ? 1 : 0,
                        child: Text(
                          _items[i].$3,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            color: _leaf,
                            fontWeight: FontWeight.w700,
                            fontSize: 11.5,
                          ),
                        ),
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

class _KpiScene extends StatelessWidget {
  final double appear;
  const _KpiScene({required this.appear});

  @override
  Widget build(BuildContext context) {
    final grow = (appear / 0.35).clamp(0.0, 1.0);
    final active = _step(appear, 4, start: 0.35, end: 0.95);
    final cards = [
      ('Total tournaments', (6 * grow).round(), 'Hosted by you'),
      ('Completed', (3 * grow).round(), 'Finished'),
      ('Live now', (1 * grow).round(), 'Being played'),
      ('Upcoming', (2 * grow).round(), 'Still to start'),
    ];
    return _Scene(
      title: 'Dashboard',
      note: 'Sample numbers',
      child: Column(
        children: [
          for (var row = 0; row < 2; row++) ...[
            if (row > 0) const SizedBox(height: 8),
            Expanded(
              child: Row(
                children: [
                  for (var col = 0; col < 2; col++) ...[
                    if (col > 0) const SizedBox(width: 8),
                    Expanded(
                      child: _kpi(
                        cards[row * 2 + col],
                        filled: row == 0 && col == 0,
                        tapped: appear > 0.35 && active == row * 2 + col,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _kpi((String, int, String) card,
      {required bool filled, required bool tapped}) {
    final fg = filled ? Colors.white : _ink;
    final sub = filled ? Colors.white70 : _muted;
    return AnimatedContainer(
      duration: _slow,
      padding: const EdgeInsets.fromLTRB(12, 4, 10, 4),
      decoration: BoxDecoration(
        color: filled ? _forest : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: tapped ? _amber : (filled ? _forest : _line),
          width: tapped ? 2.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(card.$1,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: sub, fontSize: 11.5, fontWeight: FontWeight.w600)),
          Text('${card.$2}',
              style: TextStyle(
                  color: fg,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  height: 1.1)),
          Text(card.$3,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: sub, fontSize: 10.5)),
        ],
      ),
    );
  }
}

class _FormScene extends StatelessWidget {
  final double appear;
  const _FormScene({required this.appear});

  @override
  Widget build(BuildContext context) {
    final pressed = appear < 0.12;
    return _Scene(
      title: 'New tournament',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          AnimatedContainer(
            duration: _slow,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: _forest,
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                if (pressed)
                  BoxShadow(
                    color: _mint.withValues(alpha: 0.7),
                    blurRadius: 12,
                    spreadRadius: 2,
                  ),
              ],
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add, size: 14, color: Colors.white),
                SizedBox(width: 4),
                Text('Add tournament',
                    style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 11.5)),
              ],
            ),
          ),
          _field('Tournament name', _typed('City Open', appear, 0.14, 0.4)),
          _field('Venue', _typed('Your venue', appear, 0.44, 0.66)),
          _field('Dates', _typed('12 – 13 Dec', appear, 0.7, 0.9)),
        ],
      ),
    );
  }

  Widget _field(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: _muted, fontSize: 11)),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.only(bottom: 2),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: _leaf)),
          ),
          child: Text(
            value.isEmpty ? ' ' : value,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
        ),
      ],
    );
  }
}

class _EventsFeeScene extends StatelessWidget {
  final double appear;
  const _EventsFeeScene({required this.appear});

  static const _events = [
    "Men's Singles",
    "Women's Singles",
    'Mixed Doubles',
  ];

  @override
  Widget build(BuildContext context) {
    final fee = _typed('₹500', appear, 0.5, 0.68);
    final publish = appear > 0.78;
    return _Scene(
      title: 'Events and fee',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < _events.length; i++)
                _chip(_events[i], appear > 0.06 + i * 0.1),
            ],
          ),
          const SizedBox(height: 10),
          Text('Fee per player',
              style: TextStyle(color: _muted, fontSize: 11)),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(bottom: 2),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _leaf)),
            ),
            child: Text(
              fee.isEmpty ? ' ' : fee,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
          ),
          const Spacer(),
          Align(
            alignment: Alignment.centerRight,
            child: AnimatedContainer(
              duration: _slow,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: publish ? _forest : _hatch,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                publish ? 'Published ✓' : 'Publish',
                style: TextStyle(
                  color: publish ? Colors.white : _muted,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool on) {
    return AnimatedContainer(
      duration: _slow,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: on ? _forest : const Color(0xFFF1F5F3),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: on ? Colors.white : _muted,
          fontWeight: FontWeight.w800,
          fontSize: 11.5,
        ),
      ),
    );
  }
}

class _WeekScene extends StatelessWidget {
  final double appear;
  const _WeekScene({required this.appear});

  static const _counts = [2, 4, 1, 0, 5, 3, 0];
  static const _labels = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

  @override
  Widget build(BuildContext context) {
    final grow = Curves.easeOut.transform((appear / 0.4).clamp(0.0, 1.0));
    final selected = appear < 0.6 ? 1 : 4;
    return _Scene(
      title: 'Entries this week',
      note: 'Sample week',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AnimatedOpacity(
                    duration: _slow,
                    opacity: appear > 0.42 && i == selected ? 1 : 0,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 4),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: _forest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${_counts[i]}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        widthFactor: 0.6,
                        heightFactor: _counts[i] == 0
                            ? 0.16
                            : (0.12 + 0.88 * _counts[i] / 5) * grow + 0.001,
                        child: Container(
                          decoration: BoxDecoration(
                            color: _counts[i] == 0
                                ? _hatch
                                : (i == selected ? _forest : _mint),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _labels[i],
                    style: TextStyle(
                      color: i == selected ? _forest : _muted,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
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

class _UpNextScene extends StatelessWidget {
  final double appear;
  const _UpNextScene({required this.appear});

  @override
  Widget build(BuildContext context) {
    final left = const Duration(hours: 2, seconds: 10) -
        Duration(seconds: (appear * 8).floor());
    String two(int v) => v.toString().padLeft(2, '0');
    final clock =
        '${two(left.inHours)}:${two(left.inMinutes % 60)}:${two(left.inSeconds % 60)}';
    return _Scene(
      title: 'Up next',
      note: 'Sample event',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: AnimatedOpacity(
              duration: _slow,
              opacity: appear > 0.05 ? 1 : 0,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('City Open',
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: _ink)),
                    const SizedBox(height: 4),
                    Text('12 Dec · Your venue',
                        style: TextStyle(color: _muted, fontSize: 12)),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: _forest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text('Open tournament',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 11.5)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AnimatedOpacity(
              duration: _slow,
              opacity: appear > 0.3 ? 1 : 0,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _forestDeep,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Next start',
                        style: TextStyle(
                            color: Colors.white70,
                            fontWeight: FontWeight.w700,
                            fontSize: 12)),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(clock,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 24)),
                    ),
                    const Text('hours : min : sec',
                        style: TextStyle(color: Colors.white54, fontSize: 10)),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text('Open desk',
                          style: TextStyle(
                              color: _forestDeep,
                              fontWeight: FontWeight.w800,
                              fontSize: 11.5)),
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

class _EntriesScene extends StatelessWidget {
  final double appear;
  const _EntriesScene({required this.appear});

  @override
  Widget build(BuildContext context) {
    final paid = appear > 0.72;
    final rows = [
      ('P1', 'Player one', "Men's Singles", true),
      ('P2', 'Player two', "Women's Singles", paid),
      ('P3', 'Player three', 'Mixed Doubles', true),
    ];
    return _Scene(
      title: 'Latest entries',
      note: 'Sample players',
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++)
            AnimatedOpacity(
              duration: _slow,
              opacity: appear > 0.06 + i * 0.16 ? 1 : 0,
              child: AnimatedSlide(
                duration: _slow,
                offset: appear > 0.06 + i * 0.16
                    ? Offset.zero
                    : const Offset(0.06, 0),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 14,
                        backgroundColor: _pale,
                        child: Text(rows[i].$1,
                            style: const TextStyle(
                                color: _forest,
                                fontWeight: FontWeight.w800,
                                fontSize: 10.5)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(rows[i].$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5)),
                            Text(rows[i].$3,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: _muted, fontSize: 11)),
                          ],
                        ),
                      ),
                      AnimatedContainer(
                        duration: _slow,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: rows[i].$4
                              ? const Color(0xFFD8F3DC)
                              : const Color(0xFFFFE8D6),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          rows[i].$4 ? 'Confirmed' : 'Pending',
                          style: TextStyle(
                            color:
                                rows[i].$4 ? _forest : const Color(0xFF9A3412),
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const Spacer(),
          AnimatedOpacity(
            duration: _slow,
            opacity: paid ? 1 : 0,
            child: const Text(
              'Player two paid, so it turns Confirmed.',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: _leaf, fontWeight: FontWeight.w700, fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChecklistScene extends StatelessWidget {
  final double appear;
  const _ChecklistScene({required this.appear});

  static const _steps = [
    'Publish the tournament',
    'Schedule each category',
    'Add umpires',
    'Generate the draw',
    'Go live and score',
  ];

  @override
  Widget build(BuildContext context) {
    final done = (_step(appear, _steps.length + 1)).clamp(0, _steps.length);
    return _Scene(
      title: 'Next steps',
      note: '$done of ${_steps.length} done',
      child: Column(
        children: [
          for (var i = 0; i < _steps.length; i++)
            Expanded(
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: _slow,
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: i < done ? _forest : AppColors.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: i < done ? _forest : _hatch),
                    ),
                    child: i < done
                        ? const Icon(Icons.check, size: 13, color: Colors.white)
                        : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _steps[i],
                      style: TextStyle(
                        color: i < done ? _muted : _ink,
                        fontWeight:
                            i == done ? FontWeight.w800 : FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  if (i == done)
                    const Text('Do this next',
                        style: TextStyle(
                            color: _leaf,
                            fontWeight: FontWeight.w800,
                            fontSize: 11)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DrawScene extends StatelessWidget {
  final double appear;
  const _DrawScene({required this.appear});

  @override
  Widget build(BuildContext context) {
    return _Scene(
      title: 'Draw & fixtures',
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _box('Match 1', appear > 0.1),
                _box('Match 2', appear > 0.22),
                _box('Match 3', appear > 0.34),
                _box('Match 4', appear > 0.46),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _box('Semi-final', appear > 0.6),
                _box('Semi-final', appear > 0.7),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Center(child: _box('Final', appear > 0.84))),
        ],
      ),
    );
  }

  Widget _box(String label, bool on) {
    return AnimatedOpacity(
      duration: _slow,
      opacity: on ? 1 : 0.15,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: on ? _pale : AppColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: on ? _leaf : _hatch, width: on ? 1.4 : 1),
        ),
        child: Text(label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                color: _ink, fontWeight: FontWeight.w800, fontSize: 11.5)),
      ),
    );
  }
}

class _ScoreScene extends StatelessWidget {
  final double appear;
  const _ScoreScene({required this.appear});

  @override
  Widget build(BuildContext context) {
    final added = appear > 0.5;
    final points = added ? 12 : 11;
    return _Scene(
      title: 'Matches & scoring',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _line),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(Icons.phone_android, size: 15, color: _muted),
                      SizedBox(width: 4),
                      Flexible(
                        child: Text('Your phone',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: _muted, fontSize: 11)),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Text('$points',
                      style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 36,
                          color: _forest,
                          height: 1)),
                  const Text('Side A',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                  const Spacer(),
                  AnimatedContainer(
                    duration: _slow,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: added ? _forest : const Color(0xFFE9D6B4),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      added ? 'Point added' : 'Tap to score',
                      style: TextStyle(
                        color: added ? Colors.white : const Color(0xFF2F261A),
                        fontWeight: FontWeight.w800,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _forestDeep,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  const Row(
                    children: [
                      Icon(Icons.tv_outlined, size: 15, color: Colors.white70),
                      SizedBox(width: 4),
                      Flexible(
                        child: Text('Live screen',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                TextStyle(color: Colors.white70, fontSize: 11)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const LiveBadge(label: 'LIVE', fontSize: 10),
                  const Spacer(),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: AnimatedSwitcher(
                      duration: _slow,
                      child: Text(
                        '$points – 9',
                        key: ValueKey(points),
                        maxLines: 1,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 28,
                        ),
                      ),
                    ),
                  ),
                  const Text('Court 1',
                      style: TextStyle(color: Colors.white54, fontSize: 11)),
                  const Spacer(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
