import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../utils/bwf_serve.dart';
import '../utils/scoring_sound.dart';

/// Horizontal top-down court (A left, B right) at official 13.40 × 6.10 m.
class BadmintonCourtBoard extends StatefulWidget {
  final LiveMatch match;
  final BwfServeState serve;
  final bool canScore;
  final bool live;
  final VoidCallback onPointA;
  final VoidCallback onPointB;
  final VoidCallback? onStartMatch;

  const BadmintonCourtBoard({
    super.key,
    required this.match,
    required this.serve,
    required this.canScore,
    required this.live,
    required this.onPointA,
    required this.onPointB,
    this.onStartMatch,
  });

  @override
  State<BadmintonCourtBoard> createState() => _BadmintonCourtBoardState();
}

class _BadmintonCourtBoardState extends State<BadmintonCourtBoard> {
  static const _accentA = Color(0xFF3B82F6);
  static const _accentB = Color(0xFFE11D8A);
  static const _serveRed = Color(0xFFE11D8A);

  int _prevA = -1;
  int _prevB = -1;
  bool? _flashA;

  @override
  void initState() {
    super.initState();
    _prevA = widget.match.scoreA;
    _prevB = widget.match.scoreB;
  }

  @override
  void didUpdateWidget(covariant BadmintonCourtBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final m = widget.match;
    if (_prevA >= 0 && m.scoreA > _prevA) {
      _flash(true);
    } else if (_prevB >= 0 && m.scoreB > _prevB) {
      _flash(false);
    }
    _prevA = m.scoreA;
    _prevB = m.scoreB;
  }

  void _flash(bool sideA) {
    setState(() => _flashA = sideA);
    Future<void>.delayed(const Duration(milliseconds: 380), () {
      if (mounted && _flashA == sideA) {
        setState(() => _flashA = null);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    final upcoming = m.status == LiveMatchStatus.upcoming;
    final courtName = m.court.trim().isEmpty ? 'COURT' : m.court.trim().toUpperCase();

    return LayoutBuilder(
      builder: (context, constraints) {
        // Official doubles court: 13.40 m long × 6.10 m wide.
        final width = constraints.maxWidth;
        final height = (width * (6.10 / 13.40)).clamp(132.0, 280.0);
        return SizedBox(
          height: height,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(
                  painter: _LandscapeCourtPainter(label: courtName),
                ),
                if (_flashA != null)
                  Align(
                    alignment: _flashA!
                        ? Alignment.centerLeft
                        : Alignment.centerRight,
                    child: FractionallySizedBox(
                      widthFactor: 0.5,
                      heightFactor: 1,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 120),
                        opacity: 1,
                        child: ColoredBox(
                          color: (_flashA! ? _accentA : _accentB)
                              .withValues(alpha: 0.38),
                        ),
                      ),
                    ),
                  ),
                if (widget.canScore) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: 0.5,
                      heightFactor: 1,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          ScoringSound.unlock();
                          widget.onPointA();
                        },
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FractionallySizedBox(
                      widthFactor: 0.5,
                      heightFactor: 1,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          ScoringSound.unlock();
                          widget.onPointB();
                        },
                      ),
                    ),
                  ),
                ],
                _CourtPins(
                  match: m,
                  serve: widget.serve,
                  doubles: m.isDoublesMatch,
                  upcoming: upcoming,
                ),
                if (upcoming && widget.onStartMatch != null)
                  Center(
                    child: FilledButton.icon(
                      onPressed: widget.onStartMatch,
                      style: FilledButton.styleFrom(
                        backgroundColor: _serveRed,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 14,
                        ),
                      ),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Start match'),
                    ),
                  )
                else if (upcoming && !m.hasDecidedSides)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Start match is unavailable until both sides are known.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CourtPins extends StatelessWidget {
  final LiveMatch match;
  final BwfServeState serve;
  final bool doubles;
  final bool upcoming;

  const _CourtPins({
    required this.match,
    required this.serve,
    required this.doubles,
    required this.upcoming,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final geo = _CourtGeometry(Size(constraints.maxWidth, constraints.maxHeight));
        final occupants = _occupants(geo);
        final twoA = LiveMatch.displayNamesOnSide(match.teamA).length >= 2;
        final twoB = LiveMatch.displayNamesOnSide(match.teamB).length >= 2;
        final showPairPins = doubles || (twoA && twoB);
        _CourtOccupant? server;
        _CourtOccupant? receiver;
        if (!upcoming) {
          for (final p in occupants) {
            if (serve.isServer(match, p.name)) server = p;
            if (serve.isReceiver(match, p.name)) receiver = p;
          }
        }
        return Stack(
          children: [
            if (server != null && receiver != null)
              CustomPaint(
                painter: _ServeArrowPainter(
                  from: server.box.center,
                  to: receiver.box.center,
                ),
                size: Size(constraints.maxWidth, constraints.maxHeight),
              ),
            for (final p in occupants)
              AnimatedPositioned(
                key: ValueKey('${p.sideA}-${p.name}'),
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeInOutCubic,
                left: p.box.left,
                top: p.box.top,
                width: p.box.width,
                height: p.box.height,
                child: Center(
                  child: _PlayerPin(
                    name: p.name,
                    serve: serve,
                    match: match,
                    upcoming: upcoming,
                    sideA: p.sideA,
                    compact: showPairPins,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  List<_CourtOccupant> _occupants(_CourtGeometry geo) {
    final aNames = LiveMatch.displayNamesOnSide(match.teamA);
    final bNames = LiveMatch.displayNamesOnSide(match.teamB);
    final treatDoubles = doubles || (aNames.length >= 2 && bNames.length >= 2);
    if (treatDoubles) {
      return [
        for (final sideA in [true, false])
          for (final right in [true, false])
            _CourtOccupant(
              name: (right
                      ? serve.rightPlayerOnSide(match, sideA: sideA)
                      : serve.leftPlayerOnSide(match, sideA: sideA)) ??
                  (sideA
                      ? (right
                          ? (aNames.length > 1 ? aNames[1] : aNames.first)
                          : aNames.first)
                      : (right
                          ? (bNames.length > 1 ? bNames[1] : bNames.first)
                          : bNames.first)),
              sideA: sideA,
              box: geo.serviceBox(sideA: sideA, rightCourt: right),
            ),
      ].where((p) => p.name.trim().isNotEmpty).toList();
    }

    final court = upcoming ? ServeCourt.right : serve.servingCourt(match);
    final aRight = court == ServeCourt.right;
    return [
      _CourtOccupant(
        name: match.teamA,
        sideA: true,
        box: geo.serviceBox(sideA: true, rightCourt: aRight),
      ),
      _CourtOccupant(
        name: match.teamB,
        sideA: false,
        box: geo.serviceBox(sideA: false, rightCourt: aRight),
      ),
    ].where((p) => p.name.trim().isNotEmpty).toList();
  }
}

class _CourtOccupant {
  final String name;
  final bool sideA;
  final Rect box;

  const _CourtOccupant({
    required this.name,
    required this.sideA,
    required this.box,
  });
}

/// Landscape: A left facing the net, B right. Official 13.40 × 6.10 proportions.
class _CourtGeometry {
  final Rect court;
  final double midX;
  final double midY;
  final double alley;
  final double short;
  final double long;

  _CourtGeometry(Size size)
      : court = _courtRect(size),
        midX = _courtRect(size).center.dx,
        midY = _courtRect(size).center.dy,
        alley = _courtRect(size).height * (0.46 / 6.10),
        short = _courtRect(size).width * (1.98 / 13.40),
        long = _courtRect(size).width * (0.76 / 13.40);

  static Rect _courtRect(Size size) {
    final maxW = size.width * 0.96;
    final maxH = size.height * 0.90;
    var w = maxW;
    var h = w * (6.10 / 13.40);
    if (h > maxH) {
      h = maxH;
      w = h * (13.40 / 6.10);
    }
    return Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: w,
      height: h,
    );
  }

  /// A's right court is the bottom box; B's right court is the top box.
  Rect serviceBox({required bool sideA, required bool rightCourt}) {
    final topHalf = sideA ? !rightCourt : rightCourt;
    final left = sideA ? court.left + long : midX + short;
    final right = sideA ? midX - short : court.right - long;
    final top = topHalf ? court.top + alley : midY;
    final bottom = topHalf ? midY : court.bottom - alley;
    return Rect.fromLTRB(left, top, right, bottom).deflate(3);
  }
}

class _PlayerPin extends StatelessWidget {
  final String name;
  final BwfServeState serve;
  final LiveMatch match;
  final bool upcoming;
  final bool sideA;
  final bool compact;

  const _PlayerPin({
    required this.name,
    required this.serve,
    required this.match,
    required this.upcoming,
    required this.sideA,
    this.compact = false,
  });

  bool get _server => !upcoming && serve.isServer(match, name);
  bool get _receiver => !upcoming && serve.isReceiver(match, name);

  Color get _accent =>
      sideA ? _BadmintonCourtBoardState._accentA : _BadmintonCourtBoardState._accentB;

  String get _short {
    final n = name.trim();
    if (n.contains(' / ')) return n.split(' / ').first.trim();
    final first = n.split(RegExp(r'\s+')).first;
    if (compact) {
      if (first.length <= 10) return first;
      return '${first.substring(0, 9)}…';
    }
    if (n.length <= 16) return n;
    return '${n.substring(0, 15)}…';
  }

  @override
  Widget build(BuildContext context) {
    if (name.trim().isEmpty) return const SizedBox.shrink();
    final avatar = compact ? 22.0 : 26.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: avatar,
          height: avatar,
          decoration: BoxDecoration(
            color: const Color(0xFF0B1220),
            shape: BoxShape.circle,
            border: Border.all(color: _accent, width: 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 8,
              ),
            ],
          ),
          child: Icon(Icons.person, color: _accent, size: 14),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFF0B1220).withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _accent.withValues(alpha: 0.55)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _short,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 10,
                ),
              ),
              if (_server || _receiver) ...[
                const SizedBox(height: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: _server ? _accent : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _server ? 'SERVE' : 'RECEIVE',
                    style: TextStyle(
                      color: _server ? Colors.white : const Color(0xFF0B1220),
                      fontWeight: FontWeight.w900,
                      fontSize: 8,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _LandscapeCourtPainter extends CustomPainter {
  final String label;
  const _LandscapeCourtPainter({required this.label});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = const Color(0xFF07090C));

    final court = _CourtGeometry._courtRect(size);

    final green = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Color(0xFF1A8F3C), Color(0xFF157A32), Color(0xFF1A8F3C)],
      ).createShader(court);
    canvas.drawRRect(
      RRect.fromRectAndRadius(court, const Radius.circular(3)),
      green,
    );

    Paint line(double width, [double alpha = 0.92]) => Paint()
      ..color = Colors.white.withValues(alpha: alpha)
      ..strokeWidth = width
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.square;

    canvas.drawRect(court, line(2.0));

    final midX = court.center.dx;
    final midY = court.center.dy;
    final alley = court.height * (0.46 / 6.10);
    final short = court.width * (1.98 / 13.40);
    final long = court.width * (0.76 / 13.40);

    // Doubles sidelines (singles alleys)
    canvas.drawLine(
      Offset(court.left, court.top + alley),
      Offset(court.right, court.top + alley),
      line(1.2, 0.55),
    );
    canvas.drawLine(
      Offset(court.left, court.bottom - alley),
      Offset(court.right, court.bottom - alley),
      line(1.2, 0.55),
    );

    // Short service lines
    canvas.drawLine(
      Offset(midX - short, court.top),
      Offset(midX - short, court.bottom),
      line(1.5),
    );
    canvas.drawLine(
      Offset(midX + short, court.top),
      Offset(midX + short, court.bottom),
      line(1.5),
    );

    // Doubles long service lines
    canvas.drawLine(
      Offset(court.left + long, court.top),
      Offset(court.left + long, court.bottom),
      line(1.2, 0.5),
    );
    canvas.drawLine(
      Offset(court.right - long, court.top),
      Offset(court.right - long, court.bottom),
      line(1.2, 0.5),
    );

    // Centre line each half (not across the net)
    canvas.drawLine(
      Offset(court.left, midY),
      Offset(midX - short, midY),
      line(1.4),
    );
    canvas.drawLine(
      Offset(midX + short, midY),
      Offset(court.right, midY),
      line(1.4),
    );

    // Vertical net + posts
    canvas.drawLine(
      Offset(midX, court.top - 5),
      Offset(midX, court.bottom + 5),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.95)
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(midX, court.top - 5), 3.8, Paint()..color = Colors.white);
    canvas.drawCircle(Offset(midX, court.bottom + 5), 3.8, Paint()..color = Colors.white);

    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          color: Colors.white70,
          fontWeight: FontWeight.w800,
          fontSize: 8,
          letterSpacing: 1.2,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(court.left + 6, court.top + 3));
    tp.paint(canvas, Offset(court.right - tp.width - 6, court.top + 3));
  }

  @override
  bool shouldRepaint(covariant _LandscapeCourtPainter oldDelegate) =>
      oldDelegate.label != label;
}

class _ServeArrowPainter extends CustomPainter {
  final Offset from;
  final Offset to;

  const _ServeArrowPainter({required this.from, required this.to});

  @override
  void paint(Canvas canvas, Size size) {
    final delta = to - from;
    if (delta.distance < 8) return;
    final angle = math.atan2(delta.dy, delta.dx);
    final start = from + Offset(math.cos(angle), math.sin(angle)) * 16;
    final end = to - Offset(math.cos(angle), math.sin(angle)) * 16;

    final paint = Paint()
      ..color = const Color(0xFFFDE68A)
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path()..moveTo(start.dx, start.dy);
    final dist = (end - start).distance;
    const dash = 7.0;
    const gap = 4.0;
    var travelled = 0.0;
    var drawing = true;
    while (travelled < dist) {
      final step = drawing ? dash : gap;
      final next = (travelled + step).clamp(0.0, dist);
      final p = Offset.lerp(start, end, next / dist)!;
      if (drawing) {
        path.lineTo(p.dx, p.dy);
      } else {
        path.moveTo(p.dx, p.dy);
      }
      travelled = next;
      drawing = !drawing;
    }
    canvas.drawPath(path, paint);

    final tip = Path()
      ..moveTo(end.dx, end.dy)
      ..lineTo(
        end.dx - 10 * math.cos(angle - 0.45),
        end.dy - 10 * math.sin(angle - 0.45),
      )
      ..lineTo(
        end.dx - 10 * math.cos(angle + 0.45),
        end.dy - 10 * math.sin(angle + 0.45),
      )
      ..close();
    canvas.drawPath(tip, Paint()..color = const Color(0xFFFDE68A));

    canvas.drawCircle(from, 5, Paint()..color = const Color(0xFFFDE68A));
    canvas.drawCircle(from, 2.4, Paint()..color = const Color(0xFF14532D));
  }

  @override
  bool shouldRepaint(covariant _ServeArrowPainter oldDelegate) =>
      oldDelegate.from != from || oldDelegate.to != to;
}
