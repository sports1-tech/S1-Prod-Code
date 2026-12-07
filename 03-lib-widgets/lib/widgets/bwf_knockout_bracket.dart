import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../theme/app_theme.dart';
import '../utils/bwf_bracket.dart';
import '../utils/match_player_search.dart';

/// Knockout draw. Players stack down the page; rounds read left to right.
class BwfKnockoutBracket extends StatefulWidget {
  final List<LiveMatch> matches;
  final ValueChanged<LiveMatch>? onMatchTap;
  final String highlightQuery;

  const BwfKnockoutBracket({
    super.key,
    required this.matches,
    this.onMatchTap,
    this.highlightQuery = '',
  });

  @override
  State<BwfKnockoutBracket> createState() => _BwfKnockoutBracketState();
}

class _BwfKnockoutBracketState extends State<BwfKnockoutBracket> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E2E2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => setState(() => _open = !_open),
              style: TextButton.styleFrom(foregroundColor: Colors.black),
              icon: Icon(
                _open ? Icons.expand_less : Icons.expand_more,
                size: 20,
              ),
              label: Text(
                _open ? 'Hide' : 'Expand',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
          if (_open)
            _BracketTree(
              matches: widget.matches,
              onMatchTap: widget.onMatchTap,
              highlightQuery: widget.highlightQuery,
            ),
        ],
      ),
    );
  }
}

class _BracketTree extends StatelessWidget {
  final List<LiveMatch> matches;
  final ValueChanged<LiveMatch>? onMatchTap;
  final String highlightQuery;

  const _BracketTree({
    required this.matches,
    this.onMatchTap,
    this.highlightQuery = '',
  });

  static const _headerH = 32.0;
  static const _padX = 20.0;
  static const _padY = 14.0;
  static const _gutter = 32.0;
  static const _lineH = 30.0;
  static const _pairGap = 40.0;
  static const _matchStride = 96.0;
  static const _boxPadX = 10.0;

  @override
  Widget build(BuildContext context) {
    final rounds = buildBwfBracketRounds(matches);
    if (rounds.isEmpty || rounds.first.isEmpty) {
      return const SizedBox.shrink();
    }
    final layout = _layout(rounds, DefaultTextStyle.of(context).style);
    final query = highlightQuery.trim();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        width: layout.width,
        height: layout.height,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _BracketPainter(layout.joins)),
            ),
            for (final h in layout.headers)
              Positioned(
                left: h.x,
                top: 0,
                width: h.width,
                height: _headerH,
                child: Text(
                  h.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _headerStyle.copyWith(color: AppColors.textPrimary),
                ),
              ),
            for (final line in layout.lines)
              Positioned(
                left: line.x,
                top: line.y,
                width: line.width,
                height: _lineH,
                child: _BracketLabel(
                  text: line.text,
                  champion: line.champion,
                  live: line.live,
                  highlighted: query.isNotEmpty &&
                      line.match != null &&
                      matchFeaturesPlayer(line.match!, query),
                  dimmed: query.isNotEmpty &&
                      (line.match == null ||
                          !matchFeaturesPlayer(line.match!, query)),
                  onTap: line.match == null || onMatchTap == null
                      ? null
                      : () => onMatchTap!(line.match!),
                ),
              ),
          ],
        ),
      ),
    );
  }

  _TreeLayout _layout(List<List<LiveMatch>> rounds, TextStyle base) {
    final first = rounds.first;
    final pairTops = <(double, double)>[
      for (var i = 0; i < first.length; i++)
        (
          _headerH + _padY + i * _matchStride,
          _headerH + _padY + i * _matchStride + _pairGap,
        ),
    ];

    final slotTops = <List<double>>[
      [
        for (final pair in pairTops) (pair.$1 + pair.$2) / 2,
      ],
    ];
    for (var r = 1; r < rounds.length; r++) {
      slotTops.add(_advanceYs(slotTops[r - 1], rounds[r].length));
    }

    final cols = rounds.length + 1;
    final labels = <List<String>>[
      [
        for (final match in first) ...[
          _playerLabel(match.teamA),
          _playerLabel(match.teamB),
        ],
      ],
      for (var r = 0; r < rounds.length; r++)
        [
          for (final match in rounds[r])
            r == rounds.length - 1
                ? _championLabel(match)
                : _winnerLabel(match),
        ],
    ];
    final contentWidths = <double>[
      for (var k = 0; k < cols; k++)
        _contentWidth(labels[k], champion: k == cols - 1, base: base),
    ];
    final colWidths = <double>[
      for (var k = 0; k < cols; k++)
        math.max(
          contentWidths[k],
          _columnWidth(
            labels[k],
            title: _columnTitle(k, cols),
            champion: k == cols - 1,
            base: base,
          ),
        ),
    ];
    final colXs = <double>[];
    var cursor = _padX;
    for (final width in colWidths) {
      colXs.add(cursor);
      cursor += width + _gutter;
    }
    double colX(int k) => colXs[k];
    double colW(int k) => colWidths[k];

    final headers = <_Header>[
      for (var k = 0; k < cols; k++)
        if (_columnTitle(k, cols).isNotEmpty)
          _Header(x: colX(k), width: colW(k), title: _columnTitle(k, cols)),
    ];

    final lines = <_Line>[];
    void addLine(_Line line) {
      if (line.text.isEmpty) return;
      lines.add(line);
    }

    for (var i = 0; i < first.length; i++) {
      final match = first[i];
      addLine(
        _Line(
          x: colX(0),
          y: pairTops[i].$1,
          width: colW(0),
          text: _playerLabel(match.teamA),
          match: match,
          live: match.status == LiveMatchStatus.live,
        ),
      );
      addLine(
        _Line(
          x: colX(0),
          y: pairTops[i].$2,
          width: colW(0),
          text: _playerLabel(match.teamB),
          match: match,
          live: match.status == LiveMatchStatus.live,
        ),
      );
    }

    for (var r = 0; r < rounds.length; r++) {
      final championCol = r == rounds.length - 1;
      for (var i = 0; i < rounds[r].length && i < slotTops[r].length; i++) {
        final match = rounds[r][i];
        addLine(
          _Line(
            x: colX(r + 1),
            y: slotTops[r][i],
            width: colW(r + 1),
            text: championCol ? _championLabel(match) : _winnerLabel(match),
            match: match,
            champion: championCol,
            live: match.status == LiveMatchStatus.live,
          ),
        );
      }
    }

    final joins = <_Join>[];
    for (var i = 0; i < first.length && i < slotTops.first.length; i++) {
      joins.add(
        _Join(
          fromA: _right(0, pairTops[i].$1, colX, colW),
          fromB: _right(0, pairTops[i].$2, colX, colW),
          to: _left(1, slotTops[0][i], colX),
        ),
      );
    }
    for (var r = 0; r < rounds.length - 1; r++) {
      final prev = slotTops[r];
      for (var i = 0; i < slotTops[r + 1].length; i++) {
        final a = i * 2 < prev.length ? prev[i * 2] : null;
        final b = i * 2 + 1 < prev.length ? prev[i * 2 + 1] : null;
        if (a == null && b == null) continue;
        joins.add(
          _Join(
            fromA: _right(
              r + 1,
              (a ?? b)!,
              colX,
              colW,
            ),
            fromB: a != null && b != null ? _right(r + 1, b, colX, colW) : null,
            to: _left(r + 2, slotTops[r + 1][i], colX),
          ),
        );
      }
    }

    var bottom = _headerH + _padY + _lineH;
    for (final pair in pairTops) {
      bottom = math.max(bottom, pair.$2 + _lineH);
    }
    for (final col in slotTops) {
      for (final y in col) {
        bottom = math.max(bottom, y + _lineH);
      }
    }
    return _TreeLayout(
      width: colX(cols - 1) + colW(cols - 1) + _padX,
      height: bottom + _padY,
      headers: headers,
      lines: lines,
      joins: joins,
    );
  }

  List<double> _advanceYs(List<double> prev, int count) {
    return [
      for (var i = 0; i < count; i++)
        () {
          final a = i * 2 < prev.length ? prev[i * 2] : null;
          final b = i * 2 + 1 < prev.length ? prev[i * 2 + 1] : null;
          if (a != null && b != null) return (a + b) / 2;
          if (a != null) return a;
          if (b != null) return b;
          final base = prev.isEmpty ? _headerH + _padY : prev.last;
          return base + (i + 1) * _matchStride;
        }(),
    ];
  }

  Offset _right(
    int col,
    double top,
    double Function(int) colX,
    double Function(int) colW,
  ) =>
      Offset(colX(col) + colW(col), top + _lineH / 2);

  Offset _left(int col, double top, double Function(int) colX) =>
      Offset(colX(col), top + _lineH / 2);

  double _contentWidth(
    List<String> labels, {
    required bool champion,
    required TextStyle base,
  }) {
    var width = 48.0;
    for (final label in labels) {
      width = math.max(
        width,
        _textWidth(label, base.merge(_labelStyle(champion: champion))) +
            _boxPadX * 2 +
            4,
      );
    }
    return width;
  }

  double _columnWidth(
    List<String> labels, {
    required String title,
    required bool champion,
    required TextStyle base,
  }) {
    var width =
        title.isEmpty ? 64.0 : _textWidth(title, base.merge(_headerStyle)) + 8;
    for (final label in labels) {
      width = math.max(
        width,
        _textWidth(label, base.merge(_labelStyle(champion: champion))) +
            _boxPadX * 2 +
            6,
      );
    }
    return width.clamp(64.0, 240.0);
  }

  static const _headerStyle = TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 12,
    letterSpacing: 1.15,
  );

  static TextStyle _labelStyle({required bool champion}) => TextStyle(
        fontSize: champion ? 14 : 13.5,
        fontWeight: champion ? FontWeight.w800 : FontWeight.w500,
        letterSpacing: champion ? 0.5 : 0,
        height: 1.1,
      );

  double _textWidth(String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 220);
    return painter.width;
  }

  String _columnTitle(int k, int cols) {
    if (cols <= 2) return k == 0 ? 'FINAL' : '';
    if (k == cols - 1) return 'FINAL';
    if (k == cols - 2) return 'SEMIFINAL';
    return 'ROUND ${k + 1}';
  }

  String _playerLabel(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed == 'TBD') return '';
    if (trimmed == 'BYE') return 'BYE';
    return LiveMatch.displayNamesOnSide(trimmed).join(' / ');
  }

  String? _advancedName(LiveMatch match) {
    final aBye = match.teamA.trim() == 'BYE';
    final bBye = match.teamB.trim() == 'BYE';
    if (aBye && !bBye && !LiveMatch.isPlaceholderSide(match.teamB)) {
      return _playerLabel(match.teamB);
    }
    if (bBye && !aBye && !LiveMatch.isPlaceholderSide(match.teamA)) {
      return _playerLabel(match.teamA);
    }
    if (match.status != LiveMatchStatus.finished) return null;
    if (match.sideAWon == true && !LiveMatch.isPlaceholderSide(match.teamA)) {
      return _playerLabel(match.teamA);
    }
    if (match.sideAWon == false && !LiveMatch.isPlaceholderSide(match.teamB)) {
      return _playerLabel(match.teamB);
    }
    return null;
  }

  String _winnerLabel(LiveMatch match) => _advancedName(match) ?? '';

  String _championLabel(LiveMatch match) => _advancedName(match) ?? 'CHAMPION';
}

class _TreeLayout {
  final double width;
  final double height;
  final List<_Header> headers;
  final List<_Line> lines;
  final List<_Join> joins;

  const _TreeLayout({
    required this.width,
    required this.height,
    required this.headers,
    required this.lines,
    required this.joins,
  });
}

class _Header {
  final double x;
  final double width;
  final String title;

  const _Header({required this.x, required this.width, required this.title});
}

class _Line {
  final double x;
  final double y;
  final double width;
  final String text;
  final LiveMatch? match;
  final bool champion;
  final bool live;

  const _Line({
    required this.x,
    required this.y,
    required this.width,
    required this.text,
    this.match,
    this.champion = false,
    this.live = false,
  });
}

class _Join {
  final Offset fromA;
  final Offset? fromB;
  final Offset to;

  const _Join({required this.fromA, this.fromB, required this.to});
}

class _BracketPainter extends CustomPainter {
  final List<_Join> joins;

  const _BracketPainter(this.joins);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF111111)
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.square;
    for (final join in joins) {
      final midX = (join.fromA.dx + join.to.dx) / 2;
      canvas.drawLine(join.fromA, Offset(midX, join.fromA.dy), paint);
      final other = join.fromB;
      if (other != null) {
        canvas.drawLine(other, Offset(midX, other.dy), paint);
        final top = math.min(join.fromA.dy, other.dy);
        final bottom = math.max(join.fromA.dy, other.dy);
        _strokeVertical(canvas, midX, top, bottom, paint);
      } else if (join.fromA.dy != join.to.dy) {
        _strokeVertical(canvas, midX, join.fromA.dy, join.to.dy, paint);
      }
      canvas.drawLine(Offset(midX, join.to.dy), join.to, paint);
    }
  }

  void _strokeVertical(
    Canvas canvas,
    double x,
    double y1,
    double y2,
    Paint paint,
  ) {
    canvas.drawLine(
      Offset(x, math.min(y1, y2)),
      Offset(x, math.max(y1, y2)),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _BracketPainter oldDelegate) =>
      oldDelegate.joins != joins;
}

class _BracketLabel extends StatelessWidget {
  final String text;
  final bool champion;
  final bool live;
  final bool highlighted;
  final bool dimmed;
  final VoidCallback? onTap;

  const _BracketLabel({
    required this.text,
    required this.champion,
    required this.live,
    required this.highlighted,
    required this.dimmed,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = highlighted
        ? AppColors.court
        : live
            ? AppColors.live
            : AppColors.textPrimary;
    return Opacity(
      opacity: dimmed ? 0.32 : 1,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          alignment: Alignment.centerLeft,
          padding:
              const EdgeInsets.symmetric(horizontal: _BracketTree._boxPadX),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: highlighted || live
                  ? color
                  : champion
                      ? Colors.black
                      : const Color(0xFFCFCFCF),
              width: champion || highlighted || live ? 1.5 : 1,
            ),
          ),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _BracketTree._labelStyle(champion: champion).copyWith(
              color: color,
              fontWeight:
                  champion || highlighted ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
