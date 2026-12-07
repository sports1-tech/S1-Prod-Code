import 'package:flutter_test/flutter_test.dart';

import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/utils/bwf_bracket.dart';
import 'package:sportsone/utils/tournament_scheduler.dart';

void main() {
  test('BWF round titles match draw-sheet labels', () {
    expect(bwfRoundTitle('Round of 16'), 'ROUND OF 16');
    expect(bwfRoundTitle('Quarter final'), 'QUARTER FINALS');
    expect(bwfRoundTitle('Semi final'), 'SEMI FINALS');
    expect(bwfRoundTitle('Final'), 'FINAL');
  });

  test('8-player knockout builds QF → SF → Final in tree order', () {
    final plan = scheduleKnockout(
      [for (var i = 1; i <= 8; i++) 'P$i'],
      randomize: false,
    );
    final now = DateTime(2026, 1, 1);
    final matches = <LiveMatch>[
      for (var i = 0; i < plan.length; i++)
        LiveMatch(
          id: plan[i].key,
          tournamentId: 'T',
          teamA: plan[i].teamA,
          teamB: plan[i].teamB,
          round: plan[i].round,
          startTime: now,
          status: LiveMatchStatus.upcoming,
          fixtureOrder: plan[i].fixtureOrder,
          knockoutNextMatchId: plan[i].knockoutNextKey,
          knockoutWinnerToSideA: plan[i].knockoutWinnerToSideA,
        ),
    ];
    final rounds = buildBwfBracketRounds(matches);
    expect(rounds.length, 3);
    expect(rounds[0].length, 4);
    expect(rounds[1].length, 2);
    expect(rounds[2].length, 1);
    expect(rounds[0].every((m) => m.round == 'Quarter final'), isTrue);
    expect(rounds[2].single.round, 'Final');
    expect(rounds[0][0].knockoutNextMatchId, rounds[1][0].id);
    expect(rounds[0][1].knockoutNextMatchId, rounds[1][0].id);
    expect(rounds[1][0].knockoutNextMatchId, rounds[2][0].id);
    // Classic BWF: top seed vs bottom seed in first QF.
    expect(rounds[0][0].teamA, 'P1');
    expect(rounds[0][0].teamB, 'P8');
  });

  test('16-player bracket splits into two halves meeting at final', () {
    final plan = scheduleKnockout(
      [for (var i = 1; i <= 16; i++) 'P$i'],
      randomize: false,
    );
    final r16 = plan.where((f) => f.round == 'Round of 16').toList()
      ..sort((a, b) => a.fixtureOrder.compareTo(b.fixtureOrder));
    expect(r16.length, 8);
    // First four R16 feed upper half; seeds 1 and 2 in opposite halves.
    expect(r16[0].teamA, 'P1');
    expect(r16[4].teamA, 'P2');
  });
}
