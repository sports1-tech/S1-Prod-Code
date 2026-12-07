import 'dart:math' as math;

import '../models/tournament_models.dart';
import 'match_clock.dart';

/// Estimated wall-clock finish for a tournament from timed match history.
class TournamentFinishEstimate {
  /// Finished matches that contributed to the average duration.
  final int sampleCount;

  /// Mean play duration from sampled matches.
  final Duration averageMatchDuration;

  final int finishedCount;
  final int liveCount;
  final int upcomingCount;

  /// Distinct court labels used for parallel capacity (min 1).
  final int parallelCourts;

  /// Remaining wall-clock time until all matches finish.
  final Duration? remainingWallClock;

  /// Estimated absolute finish instant (UTC), if computable.
  final DateTime? estimatedFinishAt;

  final bool tournamentComplete;

  /// Human reason when an ETA cannot be produced yet.
  final String? unavailableReason;

  const TournamentFinishEstimate({
    required this.sampleCount,
    required this.averageMatchDuration,
    required this.finishedCount,
    required this.liveCount,
    required this.upcomingCount,
    required this.parallelCourts,
    required this.remainingWallClock,
    required this.estimatedFinishAt,
    required this.tournamentComplete,
    this.unavailableReason,
  });

  bool get hasEstimate => estimatedFinishAt != null && remainingWallClock != null;

  int get remainingMatches => liveCount + upcomingCount;

  String get averageMatchLabel =>
      MatchClock.minutesLabel(_minutesCeil(averageMatchDuration));

  String remainingLabel() {
    final rem = remainingWallClock;
    if (rem == null) return '';
    return _formatSpan(rem);
  }

  String finishIstLabel() {
    final at = estimatedFinishAt;
    if (at == null) return '';
    return MatchClock.formatIstTime(at);
  }

  static int _minutesCeil(Duration d) {
    final secs = d.inSeconds;
    if (secs <= 0) return 0;
    final mins = (secs + 59) ~/ 60;
    return mins < 1 ? 1 : mins;
  }

  static String _formatSpan(Duration d) {
    final totalMins = _minutesCeil(d);
    if (totalMins < 60) return MatchClock.minutesLabel(totalMins);
    final hours = totalMins ~/ 60;
    final mins = totalMins % 60;
    if (mins == 0) {
      return hours == 1 ? '1 hour' : '$hours hours';
    }
    final h = hours == 1 ? '1 hour' : '$hours hours';
    final m = MatchClock.minutesLabel(mins);
    return '$h $m';
  }
}

/// Builds a finish estimate from tournament matches and their play timers.
abstract final class TournamentFinishEstimator {
  /// Assumed gap between consecutive matches on the same court.
  static const changeover = Duration(minutes: 2);

  /// Minimum samples before publishing an ETA.
  static const minSamples = 1;

  static TournamentFinishEstimate estimate(
    Tournament tournament,
    List<LiveMatch> matches, {
    DateTime? now,
  }) {
    final clock = (now ?? DateTime.now()).toUtc();
    final finished = matches
        .where((m) => m.status == LiveMatchStatus.finished)
        .toList();
    final live =
        matches.where((m) => m.status == LiveMatchStatus.live).toList();
    final upcoming =
        matches.where((m) => m.status == LiveMatchStatus.upcoming).toList();

    final samples = <Duration>[];
    for (final m in finished) {
      final d = matchPlayDuration(m);
      if (d != null && d.inSeconds > 30) samples.add(d);
    }

    final avg = samples.isEmpty
        ? Duration.zero
        : Duration(
            microseconds: samples
                    .map((d) => d.inMicroseconds)
                    .reduce((a, b) => a + b) ~/
                samples.length,
          );

    final courts = inferParallelCourts(matches, liveCount: live.length);
    final complete = tournament.status == TournamentStatus.completed ||
        (matches.isNotEmpty && upcoming.isEmpty && live.isEmpty);

    if (complete) {
      DateTime? lastEnd;
      for (final m in finished) {
        final end = m.playedEndedAt;
        if (end == null) continue;
        if (lastEnd == null || end.isAfter(lastEnd)) lastEnd = end;
      }
      return TournamentFinishEstimate(
        sampleCount: samples.length,
        averageMatchDuration: avg,
        finishedCount: finished.length,
        liveCount: 0,
        upcomingCount: 0,
        parallelCourts: courts,
        remainingWallClock: Duration.zero,
        estimatedFinishAt: lastEnd ?? clock,
        tournamentComplete: true,
      );
    }

    if (matches.isEmpty) {
      return TournamentFinishEstimate(
        sampleCount: 0,
        averageMatchDuration: Duration.zero,
        finishedCount: 0,
        liveCount: 0,
        upcomingCount: 0,
        parallelCourts: courts,
        remainingWallClock: null,
        estimatedFinishAt: null,
        tournamentComplete: false,
        unavailableReason: 'No fixtures yet — generate the schedule first.',
      );
    }

    if (samples.length < minSamples || avg.inSeconds <= 0) {
      return TournamentFinishEstimate(
        sampleCount: samples.length,
        averageMatchDuration: avg,
        finishedCount: finished.length,
        liveCount: live.length,
        upcomingCount: upcoming.length,
        parallelCourts: courts,
        remainingWallClock: null,
        estimatedFinishAt: null,
        tournamentComplete: false,
        unavailableReason: live.isEmpty && upcoming.isEmpty
            ? 'Waiting for timed match data.'
            : 'Finish estimator needs at least one completed match with play time '
                '(start → end). It updates automatically as matches finish.',
      );
    }

    // Remaining play load in seconds (serial court-minutes).
    var remainingPlaySecs = 0;
    for (final m in live) {
      final elapsed = MatchClock.playedMinutes(
            startedAt: m.playedStartedAt,
            now: clock,
          ) *
          60;
      final left = math.max(0, avg.inSeconds - elapsed);
      // If a live match has no start stamp, treat as a full average match.
      remainingPlaySecs += m.playedStartedAt == null ? avg.inSeconds : left;
    }
    remainingPlaySecs += upcoming.length * avg.inSeconds;

    // Changeovers: remaining matches beyond currently occupied courts.
    final remainingSlots = live.length + upcoming.length;
    final changeoverCount = math.max(0, remainingSlots - courts);
    final remainingSecs =
        remainingPlaySecs + changeoverCount * changeover.inSeconds;
    final wallSecs = (remainingSecs / courts).ceil();
    final remaining = Duration(seconds: wallSecs);
    final finishAt = clock.add(remaining);

    return TournamentFinishEstimate(
      sampleCount: samples.length,
      averageMatchDuration: avg,
      finishedCount: finished.length,
      liveCount: live.length,
      upcomingCount: upcoming.length,
      parallelCourts: courts,
      remainingWallClock: remaining,
      estimatedFinishAt: finishAt,
      tournamentComplete: false,
    );
  }

  /// Prefer wall-clock play span; fall back to summed set clocks.
  static Duration? matchPlayDuration(LiveMatch m) {
    final start = m.playedStartedAt;
    final end = m.playedEndedAt;
    if (start != null && end != null) {
      final d = end.toUtc().difference(start.toUtc());
      if (d.inSeconds > 0) return d;
    }
    if (m.setDurationsSeconds.isNotEmpty) {
      final secs = m.setDurationsSeconds.fold<int>(0, (a, b) => a + b);
      if (secs > 0) return Duration(seconds: secs);
    }
    return null;
  }

  static int inferParallelCourts(
    List<LiveMatch> matches, {
    required int liveCount,
  }) {
    final labels = <String>{};
    for (final m in matches) {
      final c = m.court.trim();
      if (c.isNotEmpty) labels.add(c.toLowerCase());
    }
    if (labels.isNotEmpty) return labels.length;
    return math.max(1, liveCount);
  }
}
