import 'package:flutter_test/flutter_test.dart';

import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/utils/match_clock.dart';

void main() {
  test('formats IST from UTC midnight correctly', () {
    // 18:30 UTC on 7 Aug → 12:00 AM IST on 8 Aug
    final utc = DateTime.utc(2026, 8, 7, 18, 30);
    expect(MatchClock.formatIstTime(utc), '12:00 AM IST');
  });

  test('formats afternoon IST', () {
    final utc = DateTime.utc(2026, 8, 8, 6, 45); // 12:15 PM IST
    expect(MatchClock.formatIstTime(utc), '12:15 PM IST');
  });

  test('played minutes floors to at least 1 once started', () {
    final start = DateTime.utc(2026, 8, 8, 6, 0);
    final end = start.add(const Duration(seconds: 40));
    expect(
      MatchClock.playedMinutes(startedAt: start, endedAt: end),
      1,
    );
    expect(
      MatchClock.playedMinutes(
        startedAt: start,
        endedAt: start.add(const Duration(minutes: 36)),
      ),
      36,
    );
  });

  test('total play time is the sum of set minutes', () {
    final match = LiveMatch(
      id: 'M-test',
      tournamentId: 'T-test',
      teamA: 'A',
      teamB: 'B',
      round: 'Final',
      startTime: DateTime.utc(2026, 8, 8, 10),
      status: LiveMatchStatus.finished,
      playedStartedAt: DateTime.utc(2026, 8, 8, 10, 5),
      playedEndedAt: DateTime.utc(2026, 8, 8, 10, 6),
      setDurationsSeconds: const [40, 50],
      periods: const [(21, 3), (21, 0)],
    );
    expect(match.totalPlayedMinutes(), 2);
    expect(match.totalPlayLabel(), 'Total time: 2 mins');
    expect(match.setPlaySummary(), 'Set 1: 1 min · Set 2: 1 min');
    expect(
      match.matchPlaySummary(),
      contains('Match Played for: 2 mins'),
    );
  });
}
