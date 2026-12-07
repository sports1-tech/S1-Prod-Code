import 'dart:async';

import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import '../theme/app_theme.dart';
import '../utils/match_clock.dart';

/// Live-updating IST start time + minutes played for a match (and sets).
class MatchPlayTimerText extends StatefulWidget {
  final LiveMatch match;
  final bool compact;
  final bool showSets;

  /// Started-at + set lines, with a dedicated **Total time** row (match-complete).
  final bool emphasizeTotal;
  final TextAlign textAlign;
  final TextStyle? style;
  final TextStyle? setStyle;
  final TextStyle? totalStyle;
  final Color? color;

  const MatchPlayTimerText({
    super.key,
    required this.match,
    this.compact = false,
    this.showSets = true,
    this.emphasizeTotal = false,
    this.textAlign = TextAlign.start,
    this.style,
    this.setStyle,
    this.totalStyle,
    this.color,
  });

  @override
  State<MatchPlayTimerText> createState() => _MatchPlayTimerTextState();
}

class _MatchPlayTimerTextState extends State<MatchPlayTimerText> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant MatchPlayTimerText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.match.id != widget.match.id ||
        oldWidget.match.status != widget.match.status) {
      _syncTicker();
    }
  }

  void _syncTicker() {
    _ticker?.cancel();
    _ticker = null;
    if (widget.match.status == LiveMatchStatus.live &&
        widget.match.playedStartedAt != null) {
      _ticker = Timer.periodic(const Duration(seconds: 15), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    if (m.playedStartedAt == null) return const SizedBox.shrink();

    final now = DateTime.now().toUtc();
    final sets = widget.showSets ? m.setPlaySummary(now: now) : '';
    final color = widget.color ?? AppColors.textSecondary;
    final align = widget.textAlign;
    final cross = switch (align) {
      TextAlign.center => CrossAxisAlignment.center,
      TextAlign.right || TextAlign.end => CrossAxisAlignment.end,
      _ => CrossAxisAlignment.start,
    };

    final summaryStyle = widget.style ??
        TextStyle(
          color: color,
          fontSize: widget.compact ? 11 : 12,
          fontWeight: FontWeight.w600,
          height: 1.3,
        );
    final setStyle = widget.setStyle ??
        TextStyle(
          color: color.withValues(alpha: 0.9),
          fontSize: widget.compact ? 10 : 11,
          fontWeight: FontWeight.w500,
          height: 1.3,
        );

    if (widget.emphasizeTotal && m.playedStartedAt != null) {
      return Column(
        crossAxisAlignment: cross,
        children: [
          Text(
            'Started at ${MatchClock.formatIstTime(m.playedStartedAt!)}',
            textAlign: align,
            style: summaryStyle,
          ),
          const SizedBox(height: 4),
          Text(
            m.totalPlayLabel(now: now),
            textAlign: align,
            style: widget.totalStyle ??
                summaryStyle.copyWith(
                  fontWeight: FontWeight.w800,
                  fontSize: (summaryStyle.fontSize ?? 12) + 1,
                ),
          ),
          if (sets.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(sets, textAlign: align, style: setStyle),
          ],
        ],
      );
    }

    final summary = widget.compact
        ? m.matchPlaySummaryShort(now: now)
        : m.matchPlaySummary(now: now);

    return Column(
      crossAxisAlignment: cross,
      children: [
        Text(summary, textAlign: align, style: summaryStyle),
        if (sets.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(sets, textAlign: align, style: setStyle),
        ],
      ],
    );
  }
}
