import 'package:flutter_test/flutter_test.dart';

import 'package:sportsone/utils/tournament_scheduler.dart';
import 'package:sportsone/utils/tournament_standings.dart';

void main() {
  test('single pool advances top half power-of-two (16 → 8)', () {
    expect(knockoutFieldFromPool(16, 2), 8);
    expect(knockoutFieldFromPool(8, 2), 4);
    expect(knockoutFieldFromPool(12, 2), 4);
    expect(knockoutFieldFromPool(4, 2), 2);
  });

  test('8 advancers create quarter, semi, and final with BWF pairings', () {
    final plan = scheduleKnockoutFromGroups(
      advancers: [for (var i = 1; i <= 8; i++) 'P$i'],
    );
    final rounds = plan.map((f) => f.round).toSet();
    expect(rounds, containsAll(['Quarter final', 'Semi final', 'Final']));
    expect(plan.where((f) => f.round == 'Quarter final').length, 4);
    expect(plan.where((f) => f.round == 'Semi final').length, 2);
    expect(plan.where((f) => f.round == 'Final').length, 1);
    final qf = plan.where((f) => f.round == 'Quarter final').toList()
      ..sort((a, b) => a.fixtureOrder.compareTo(b.fixtureOrder));
    expect(qf.map((f) => '${f.teamA}-${f.teamB}').toList(), [
      'P1-P8',
      'P4-P5',
      'P2-P7',
      'P3-P6',
    ]);
  });

  test('6 advancers pad to 8 and still create quarters', () {
    final plan = scheduleKnockoutFromGroups(
      advancers: [for (var i = 1; i <= 6; i++) 'P$i'],
    );
    final rounds = plan.map((f) => f.round).toSet();
    expect(rounds, contains('Quarter final'));
    expect(rounds, contains('Semi final'));
    expect(rounds, contains('Final'));
  });

  test('4 advancers create semi + final with 1v3 and 2v4', () {
    final plan = scheduleKnockoutFromGroups(
      advancers: ['A', 'B', 'C', 'D'],
    );
    final rounds = plan.map((f) => f.round).toSet();
    expect(rounds, isNot(contains('Quarter final')));
    expect(rounds, containsAll(['Semi final', 'Final']));
    final sf = plan.where((f) => f.round == 'Semi final').toList()
      ..sort((a, b) => a.fixtureOrder.compareTo(b.fixtureOrder));
    expect(sf.map((f) => '${f.teamA}-${f.teamB}').toList(), [
      'A-C',
      'B-D',
    ]);
  });
}
