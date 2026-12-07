import '../models/tournament_models.dart';

/// IST (UTC+05:30) wall-clock helpers for match play timers.
abstract final class MatchClock {
  static const istOffset = Duration(hours: 5, minutes: 30);

  /// Convert any instant to IST civil time components.
  static DateTime toIst(DateTime instant) =>
      instant.toUtc().add(istOffset);

  /// e.g. `12:00 AM IST`
  static String formatIstTime(DateTime instant) {
    final ist = toIst(instant);
    final hour24 = ist.hour;
    final minute = ist.minute.toString().padLeft(2, '0');
    final period = hour24 >= 12 ? 'PM' : 'AM';
    final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
    return '$hour12:$minute $period IST';
  }

  /// Whole minutes elapsed. Live matches use wall clock "now".
  static int playedMinutes({
    required DateTime? startedAt,
    DateTime? endedAt,
    DateTime? now,
  }) {
    if (startedAt == null) return 0;
    final end = endedAt ?? now ?? DateTime.now().toUtc();
    final secs = end.toUtc().difference(startedAt.toUtc()).inSeconds;
    if (secs <= 0) return 0;
    final mins = secs ~/ 60;
    return mins < 1 ? 1 : mins;
  }

  static String minutesLabel(int mins) =>
      mins == 1 ? '1 min' : '$mins mins';

  /// Whole minutes for a recorded set. Sub-minute play still counts as 1 min.
  static int setMinutes(int seconds) {
    if (seconds <= 0) return 0;
    final mins = seconds ~/ 60;
    return mins < 1 ? 1 : mins;
  }
}

extension LiveMatchPlayTimer on LiveMatch {
  /// Total time the match was played: sum of set clocks (plus the live set).
  int totalPlayedMinutes({DateTime? now}) {
    var mins = 0;
    for (final secs in setDurationsSeconds) {
      mins += MatchClock.setMinutes(secs);
    }
    if (status == LiveMatchStatus.live && currentSetStartedAt != null) {
      mins += MatchClock.playedMinutes(
        startedAt: currentSetStartedAt,
        now: now,
      );
    }
    if (mins > 0) return mins;
    return MatchClock.playedMinutes(
      startedAt: playedStartedAt,
      endedAt: status == LiveMatchStatus.finished ? playedEndedAt : null,
      now: now,
    );
  }

  String totalPlayLabel({DateTime? now}) =>
      'Total time: ${MatchClock.minutesLabel(totalPlayedMinutes(now: now))}';

  /// Card / list line: start time in IST + total minutes played.
  String matchPlaySummary({DateTime? now}) {
    final started = playedStartedAt;
    if (started == null) return '';
    return 'Started at ${MatchClock.formatIstTime(started)} '
        '(Match Played for: ${MatchClock.minutesLabel(totalPlayedMinutes(now: now))})';
  }

  /// Short chip for compact cards.
  String matchPlaySummaryShort({DateTime? now}) {
    final started = playedStartedAt;
    if (started == null) return '';
    return '${MatchClock.formatIstTime(started)} · '
        '${MatchClock.minutesLabel(totalPlayedMinutes(now: now))}';
  }

  /// Per-set durations, including the live set when in progress.
  String setPlaySummary({DateTime? now}) {
    final parts = <String>[];
    for (var i = 0; i < setDurationsSeconds.length; i++) {
      final mins = MatchClock.setMinutes(setDurationsSeconds[i]);
      if (mins > 0) {
        parts.add('Set ${i + 1}: ${MatchClock.minutesLabel(mins)}');
      }
    }
    if (status == LiveMatchStatus.live && currentSetStartedAt != null) {
      final mins = MatchClock.playedMinutes(
        startedAt: currentSetStartedAt,
        now: now,
      );
      parts.add('Set ${periods.length + 1}: ${MatchClock.minutesLabel(mins)}');
    }
    return parts.join(' · ');
  }
}
