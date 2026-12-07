import 'package:flutter/material.dart';

import '../models/tournament_models.dart';
import 'tournament_finish_estimator.dart';

/// Pure court-timetable helpers: overlap checks, slot proposals, averages.
///
/// Intervals are start-inclusive / end-exclusive: [start, end).
abstract final class CourtScheduleEngine {
  static bool isFinalRound(LiveMatch m) {
    final r = m.round.trim().toLowerCase();
    return r == 'final';
  }

  static bool isSemiFinalRound(LiveMatch m) {
    final r = m.round.trim().toLowerCase();
    return r.contains('semi');
  }

  static int slotMinutesOf(LiveMatch m, {int fallback = 15}) {
    final n = m.scheduleSlotMinutes;
    if (n >= 5 && n <= 180) return n;
    return fallback.clamp(5, 180);
  }

  static DateTime plannedEnd(LiveMatch m, {int fallbackSlot = 15}) =>
      m.startTime.toLocal().add(
            Duration(minutes: slotMinutesOf(m, fallback: fallbackSlot)),
          );

  /// True when [aStart, aEnd) overlaps [bStart, bEnd).
  static bool overlaps(
    DateTime aStart,
    DateTime aEnd,
    DateTime bStart,
    DateTime bEnd,
  ) {
    return aStart.isBefore(bEnd) && bStart.isBefore(aEnd);
  }

  static bool windowsOverlap(LiveMatch a, LiveMatch b, {int fallbackSlot = 15}) {
    if (a.id == b.id) return false;
    final aStart = a.startTime.toLocal();
    final bStart = b.startTime.toLocal();
    return overlaps(
      aStart,
      plannedEnd(a, fallbackSlot: fallbackSlot),
      bStart,
      plannedEnd(b, fallbackSlot: fallbackSlot),
    );
  }

  /// Actual play duration in whole minutes (null if missing/invalid).
  static int? actualDurationMinutes(LiveMatch m) {
    final d = TournamentFinishEstimator.matchPlayDuration(m);
    if (d == null || d.inSeconds <= 0) return null;
    final mins = (d.inSeconds + 59) ~/ 60; // ceil to whole minutes
    return mins < 1 ? 1 : mins;
  }

  /// Cumulative average of valid completed matches on [court] (minutes).
  static int? cumulativeAverageMinutes({
    required List<LiveMatch> tournamentMatches,
    required String court,
  }) {
    final label = court.trim();
    if (label.isEmpty) return null;
    final samples = <int>[];
    for (final m in tournamentMatches) {
      if (m.status != LiveMatchStatus.finished) continue;
      if (m.court.trim() != label) continue;
      if (m.teamA == 'BYE' || m.teamB == 'BYE') continue;
      final mins = actualDurationMinutes(m);
      if (mins != null) samples.add(mins);
    }
    if (samples.isEmpty) return null;
    final sum = samples.fold<int>(0, (a, b) => a + b);
    final avg = (sum / samples.length).round();
    return avg < 1 ? 1 : avg;
  }

  /// Latest completed match on [court] by actual end time.
  static LiveMatch? latestCompletedOnCourt({
    required List<LiveMatch> tournamentMatches,
    required String court,
  }) {
    final label = court.trim();
    LiveMatch? best;
    DateTime? bestEnd;
    for (final m in tournamentMatches) {
      if (m.status != LiveMatchStatus.finished) continue;
      if (m.court.trim() != label) continue;
      final end = m.playedEndedAt?.toLocal() ?? m.startTime.toLocal();
      if (bestEnd == null || end.isAfter(bestEnd)) {
        bestEnd = end;
        best = m;
      }
    }
    return best;
  }

  /// Eligible upcoming matches on [court] in schedule order.
  static List<LiveMatch> eligibleUpcomingOnCourt({
    required List<LiveMatch> tournamentMatches,
    required String court,
  }) {
    final label = court.trim();
    final list = tournamentMatches.where((m) {
      if (m.status != LiveMatchStatus.upcoming) return false;
      if (m.court.trim() != label) return false;
      if (m.teamA == 'BYE' || m.teamB == 'BYE') return false;
      if (m.scheduleFixed) return false;
      return true;
    }).toList()
      ..sort((a, b) {
        final byTime = a.startTime.compareTo(b.startTime);
        if (byTime != 0) return byTime;
        final byOrder = a.fixtureOrder.compareTo(b.fixtureOrder);
        if (byOrder != 0) return byOrder;
        return a.id.compareTo(b.id);
      });
    return list;
  }

  static List<String> playerKeys(LiveMatch m) {
    final names = <String>{
      ...LiveMatch.displayNamesOnSide(m.teamA),
      ...LiveMatch.displayNamesOnSide(m.teamB),
    };
    return [
      for (final n in names)
        if (_isRealPlayerKey(n)) n.trim().toLowerCase(),
    ];
  }

  static bool _isRealPlayerKey(String raw) {
    final n = raw.trim().toLowerCase();
    if (n.isEmpty) return false;
    if (n == 'bye' || n == 'tbd') return false;
    if (n.startsWith('winner')) return false;
    if (n.startsWith('loser')) return false;
    if (RegExp(r'^\?+$').hasMatch(n)) return false;
    return true;
  }

  /// Upcoming (not live/finished) matches on [court] that start at or after
  /// [fromStartInclusive], excluding [excludeMatchId]. Used for delay cascades.
  static List<LiveMatch> subsequentOnCourt({
    required List<LiveMatch> tournamentMatches,
    required String court,
    required DateTime fromStartInclusive,
    required String excludeMatchId,
  }) {
    final label = court.trim();
    final from = fromStartInclusive.toLocal();
    final list = tournamentMatches.where((m) {
      if (m.id == excludeMatchId) return false;
      if (m.status != LiveMatchStatus.upcoming) return false;
      if (m.teamA == 'BYE' || m.teamB == 'BYE') return false;
      if (m.court.trim() != label) return false;
      return !m.startTime.toLocal().isBefore(from);
    }).toList()
      ..sort((a, b) {
        final byTime = a.startTime.compareTo(b.startTime);
        if (byTime != 0) return byTime;
        return a.fixtureOrder.compareTo(b.fixtureOrder);
      });
    return list;
  }

  /// Find first court conflict for [start, end) on [court].
  static LiveMatch? findCourtConflict({
    required List<LiveMatch> tournamentMatches,
    required String court,
    required DateTime start,
    required DateTime end,
    Set<String> ignoreMatchIds = const {},
    int fallbackSlot = 15,
  }) {
    final label = court.trim();
    final localStart = start.toLocal();
    final localEnd = end.toLocal();
    for (final other in tournamentMatches) {
      if (ignoreMatchIds.contains(other.id)) continue;
      if (other.teamA == 'BYE' || other.teamB == 'BYE') continue;
      if (other.court.trim() != label) continue;
      if (other.court.trim().isEmpty) continue;
      final oStart = other.startTime.toLocal();
      final oEnd = plannedEnd(other, fallbackSlot: fallbackSlot);
      if (overlaps(localStart, localEnd, oStart, oEnd)) return other;
    }
    return null;
  }

  /// Find first player double-book conflict for [start, end).
  /// Same person when both sides resolve to a registration id.
  /// Otherwise the normalised name is the key.
  static bool sameParticipant(
    String a,
    String b,
    String Function(String displayName)? identityOf,
  ) {
    if (identityOf == null) return a == b;
    final ia = identityOf(a);
    final ib = identityOf(b);
    if (ia.startsWith('id:') && ib.startsWith('id:')) return ia == ib;
    return a == b;
  }

  static String? sharedParticipant(
    LiveMatch a,
    LiveMatch b,
    String Function(String displayName)? identityOf,
  ) {
    for (final ka in playerKeys(a)) {
      for (final kb in playerKeys(b)) {
        if (sameParticipant(ka, kb, identityOf)) return ka;
      }
    }
    return null;
  }

  /// Minutes between two windows. Negative when they overlap.
  static int gapBetweenWindows(
    DateTime aStart,
    DateTime aEnd,
    DateTime bStart,
    DateTime bEnd,
  ) {
    if (!aEnd.isAfter(bStart)) return bStart.difference(aEnd).inMinutes;
    if (!bEnd.isAfter(aStart)) return aStart.difference(bEnd).inMinutes;
    return -1;
  }

  static ({LiveMatch match, String player})? findPlayerConflict({
    required List<LiveMatch> tournamentMatches,
    required LiveMatch candidate,
    required DateTime start,
    required DateTime end,
    Set<String> ignoreMatchIds = const {},
    int fallbackSlot = 15,
    String Function(String displayName)? identityOf,
  }) {
    final keys = playerKeys(candidate);
    if (keys.isEmpty) return null;
    final localStart = start.toLocal();
    final localEnd = end.toLocal();
    final probe = LiveMatch(
      id: candidate.id,
      tournamentId: candidate.tournamentId,
      teamA: candidate.teamA,
      teamB: candidate.teamB,
      round: candidate.round,
      startTime: localStart,
      status: candidate.status,
      category: candidate.category,
      scheduleSlotMinutes: slotMinutesOf(candidate, fallback: fallbackSlot),
      court: candidate.court,
    );
    for (final other in tournamentMatches) {
      if (other.id == candidate.id) continue;
      if (ignoreMatchIds.contains(other.id)) continue;
      if (other.status == LiveMatchStatus.finished) continue;
      if (other.teamA == 'BYE' || other.teamB == 'BYE') continue;
      if (other.court.trim().isEmpty) continue;
      final oStart = other.startTime.toLocal();
      final oEnd = plannedEnd(other, fallbackSlot: fallbackSlot);
      if (!overlaps(localStart, localEnd, oStart, oEnd)) continue;
      final shared = sharedParticipant(probe, other, identityOf);
      if (shared != null) return (match: other, player: shared);
    }
    return null;
  }

  /// Rest shorter than [requiredRestMinutes], using the real finish time
  /// once a match is complete. Overlaps report a negative gap.
  static ({LiveMatch match, String player, int gapMinutes})? findRestConflict({
    required List<LiveMatch> tournamentMatches,
    required LiveMatch candidate,
    required DateTime start,
    required DateTime end,
    Set<String> ignoreMatchIds = const {},
    int fallbackSlot = 15,
    int requiredRestMinutes = 15,
    String Function(String displayName)? identityOf,
  }) {
    final localStart = start.toLocal();
    final localEnd = end.toLocal();
    ({LiveMatch match, String player, int gapMinutes})? worst;
    for (final other in tournamentMatches) {
      if (other.id == candidate.id) continue;
      if (ignoreMatchIds.contains(other.id)) continue;
      if (other.teamA == 'BYE' || other.teamB == 'BYE') continue;
      if (other.court.trim().isEmpty) continue;
      final player = sharedParticipant(candidate, other, identityOf);
      if (player == null) continue;
      final otherStart = other.startTime.toLocal();
      final otherEnd = effectiveEnd(other, fallbackSlot: fallbackSlot);
      final int gap;
      if (!otherEnd.isAfter(localStart)) {
        gap = localStart.difference(otherEnd).inMinutes;
      } else if (!localEnd.isAfter(otherStart)) {
        gap = otherStart.difference(localEnd).inMinutes;
      } else {
        final raw = localStart.difference(otherEnd).inMinutes;
        gap = raw < 0 ? raw : -1;
      }
      if (gap >= requiredRestMinutes) continue;
      if (worst == null || gap < worst.gapMinutes) {
        worst = (match: other, player: player, gapMinutes: gap);
      }
    }
    return worst;
  }

  static ({LiveMatch match, String umpire})? findUmpireConflict({
    required List<LiveMatch> tournamentMatches,
    required String? umpireId,
    required DateTime start,
    required DateTime end,
    required String ignoreMatchId,
    int fallbackSlot = 15,
  }) {
    final id = (umpireId ?? '').trim();
    if (id.isEmpty) return null;
    final localStart = start.toLocal();
    final localEnd = end.toLocal();
    for (final other in tournamentMatches) {
      if (other.id == ignoreMatchId) continue;
      if ((other.umpireId ?? '').trim() != id) continue;
      if (other.court.trim().isEmpty) continue;
      final oStart = other.startTime.toLocal();
      final oEnd = plannedEnd(other, fallbackSlot: fallbackSlot);
      if (!overlaps(localStart, localEnd, oStart, oEnd)) continue;
      return (match: other, umpire: other.umpireName ?? id);
    }
    return null;
  }

  static String restConflictMessage({
    required String player,
    required int gapMinutes,
    required LiveMatch other,
    int requiredMinutes = 15,
    int fallbackSlot = 15,
  }) {
    final when = formatRange(
      other.startTime.toLocal(),
      plannedEnd(other, fallbackSlot: fallbackSlot),
    );
    final who =
        '${other.category.shortLabel} ${other.teamA} vs ${other.teamB} ($when)';
    if (gapMinutes < 0) {
      return '$player overlaps $who. Players need $requiredMinutes min rest.';
    }
    return '$player has $gapMinutes min rest before $who. '
        'Minimum is $requiredMinutes min.';
  }

  /// Build consecutive slot proposals for [pool] starting at [sessionStart].
  static List<({LiveMatch match, DateTime start, DateTime end})> proposeSlots({
    required List<LiveMatch> pool,
    required DateTime sessionStart,
    required int slotMinutes,
  }) {
    final slot = Duration(minutes: slotMinutes.clamp(5, 180));
    var cursor = sessionStart.toLocal();
    final out = <({LiveMatch match, DateTime start, DateTime end})>[];
    for (final m in pool) {
      final start = cursor;
      final end = start.add(slot);
      out.add((match: m, start: start, end: end));
      cursor = end;
    }
    return out;
  }

  /// Snap a pointer Y inside a court column to a start time.
  ///
  /// [localDy] is measured from the top of the time grid. [pxPerMinute] is the
  /// grid scale. Times snap to [snapMinutes] and never land before [gridStart].
  static DateTime snapPointerToStart({
    required DateTime gridStart,
    required double localDy,
    required double pxPerMinute,
    int snapMinutes = 5,
  }) {
    final scale = pxPerMinute <= 0 ? 1.0 : pxPerMinute;
    final snap = snapMinutes < 1 ? 1 : snapMinutes;
    var mins = (localDy / scale).round();
    if (mins < 0) mins = 0;
    mins = (mins / snap).round() * snap;
    return gridStart.add(Duration(minutes: mins));
  }

  /// Visible window for the day grid. Empty days open at [sessionStart]
  /// for eight hours. Days with matches pad 30 minutes around them and
  /// stay at least six hours tall.
  static ({DateTime start, DateTime end}) calendarWindow({
    required DateTime day,
    required TimeOfDay sessionStart,
    required List<DateTime> starts,
    required List<DateTime> ends,
  }) {
    DateTime floor30(DateTime t) {
      final m = t.minute - t.minute % 30;
      return DateTime(t.year, t.month, t.day, t.hour, m);
    }

    DateTime ceil30(DateTime t) {
      final floored = floor30(t);
      if (t.minute % 30 == 0 && t.second == 0 && t.millisecond == 0) {
        return DateTime(t.year, t.month, t.day, t.hour, t.minute);
      }
      return floored.add(const Duration(minutes: 30));
    }

    if (starts.isEmpty || ends.isEmpty) {
      final open = floor30(DateTime(
        day.year,
        day.month,
        day.day,
        sessionStart.hour,
        sessionStart.minute,
      ));
      return (start: open, end: open.add(const Duration(hours: 8)));
    }
    var start = floor30(starts.reduce((a, b) => a.isBefore(b) ? a : b))
        .subtract(const Duration(minutes: 30));
    var end = ceil30(ends.reduce((a, b) => a.isAfter(b) ? a : b))
        .add(const Duration(minutes: 30));
    if (end.difference(start) < const Duration(hours: 6)) {
      end = start.add(const Duration(hours: 6));
    }
    return (start: start, end: end);
  }

  /// When play has finished, rest is measured from the real end time.
  static DateTime effectiveEnd(LiveMatch m, {int fallbackSlot = 15}) {
    final actual = m.playedEndedAt;
    if (m.status == LiveMatchStatus.finished && actual != null) {
      return actual.toLocal();
    }
    return plannedEnd(m, fallbackSlot: fallbackSlot);
  }

  /// Minutes from [earlier]'s end until [later] starts. Negative when they overlap.
  static int restGapMinutes(LiveMatch earlier, LiveMatch later,
      {int fallbackSlot = 15}) {
    final end = effectiveEnd(earlier, fallbackSlot: fallbackSlot);
    return later.startTime.toLocal().difference(end).inMinutes;
  }

  /// Same player booked again before [requiredRestMinutes] of rest.
  ///
  /// [identityOf] should return a stable participant id. When omitted, the
  /// normalised side name is used — match records store names, and organisers
  /// who registered the same account across categories share that name key.
  static List<PlayerRestClash> restClashes({
    required List<LiveMatch> matches,
    int requiredRestMinutes = 15,
    int fallbackSlot = 15,
    String Function(String displayName)? identityOf,
  }) {
    final byPlayer = <String, ({String label, List<LiveMatch> matches})>{};
    for (final match in matches) {
      if (match.teamA == 'BYE' || match.teamB == 'BYE') continue;
      if (match.court.trim().isEmpty) continue;
      for (final name in playerKeys(match)) {
        final id = identityOf?.call(name) ?? name;
        final bucket = byPlayer.putIfAbsent(
          id,
          () => (label: name, matches: <LiveMatch>[]),
        );
        if (!bucket.matches.any((m) => m.id == match.id)) {
          bucket.matches.add(match);
        }
      }
    }
    final clashes = <PlayerRestClash>[];
    for (final entry in byPlayer.entries) {
      final list = entry.value.matches.toList()
        ..sort((a, b) => a.startTime.compareTo(b.startTime));
      for (var i = 0; i < list.length - 1; i++) {
        final earlier = list[i];
        final later = list[i + 1];
        if (earlier.id == later.id) continue;
        final gap = restGapMinutes(earlier, later, fallbackSlot: fallbackSlot);
        if (gap < requiredRestMinutes) {
          clashes.add(PlayerRestClash(
            playerKey: entry.key,
            playerLabel: entry.value.label,
            earlier: earlier,
            later: later,
            gapMinutes: gap,
            requiredMinutes: requiredRestMinutes,
          ));
        }
      }
    }
    return clashes;
  }

  static List<({LiveMatch a, LiveMatch b})> courtOverlaps({
    required List<LiveMatch> matches,
    int fallbackSlot = 15,
  }) {
    final out = <({LiveMatch a, LiveMatch b})>[];
    final scheduled = matches
        .where((m) =>
            m.court.trim().isNotEmpty && m.teamA != 'BYE' && m.teamB != 'BYE')
        .toList();
    for (var i = 0; i < scheduled.length; i++) {
      for (var j = i + 1; j < scheduled.length; j++) {
        final a = scheduled[i];
        final b = scheduled[j];
        if (a.court.trim() != b.court.trim()) continue;
        if (!windowsOverlap(a, b, fallbackSlot: fallbackSlot)) continue;
        out.add((a: a, b: b));
      }
    }
    return out;
  }

  /// Umpire booked on two matches whose planned windows overlap.
  static List<({LiveMatch a, LiveMatch b, String umpire})> umpireOverlaps({
    required List<LiveMatch> matches,
    int fallbackSlot = 15,
  }) {
    final out = <({LiveMatch a, LiveMatch b, String umpire})>[];
    final scheduled = matches
        .where((m) => m.court.trim().isNotEmpty && (m.umpireId ?? '').isNotEmpty)
        .toList();
    for (var i = 0; i < scheduled.length; i++) {
      for (var j = i + 1; j < scheduled.length; j++) {
        final a = scheduled[i];
        final b = scheduled[j];
        if (a.umpireId != b.umpireId) continue;
        if (!windowsOverlap(a, b, fallbackSlot: fallbackSlot)) continue;
        out.add((a: a, b: b, umpire: a.umpireName ?? a.umpireId!));
      }
    }
    return out;
  }

  static String roundCode(String round) {
    final r = round.trim().toLowerCase();
    if (r.contains('quarter')) return 'QF';
    if (r.contains('semi')) return 'SF';
    if (r == 'final' || (r.contains('final') && !r.contains('semi'))) return 'F';
    final of = RegExp(r'round of (\d+)').firstMatch(r);
    if (of != null) return 'R${of.group(1)}';
    final n = RegExp(r'round\s*(\d+)').firstMatch(r);
    if (n != null) return 'R${n.group(1)}';
    if (r.isEmpty) return 'M';
    return round.length <= 4 ? round : round.substring(0, 4);
  }

  static String formatRange(DateTime start, DateTime end) {
    String t(DateTime d) {
      final local = d.toLocal();
      final h24 = local.hour;
      final m = local.minute.toString().padLeft(2, '0');
      final ap = h24 >= 12 ? 'PM' : 'AM';
      final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
      return '$h12:$m $ap';
    }

    return '${t(start)}–${t(end)}';
  }
}

class PlayerRestClash {
  final String playerKey;
  final String playerLabel;
  final LiveMatch earlier;
  final LiveMatch later;
  final int gapMinutes;
  final int requiredMinutes;

  const PlayerRestClash({
    required this.playerKey,
    required this.playerLabel,
    required this.earlier,
    required this.later,
    required this.gapMinutes,
    required this.requiredMinutes,
  });

  bool get overlaps => gapMinutes < 0;
}
