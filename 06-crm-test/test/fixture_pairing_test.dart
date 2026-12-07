import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/utils/tournament_scheduler.dart';

void main() {
  test('arrangeFirstVsThirdBracket pairs 1v3 and 2v4', () {
    final slots = arrangeFirstVsThirdBracket(
      ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'],
    );
    expect(slots, ['A', 'C', 'B', 'D', 'E', 'G', 'F', 'H']);
  });

  test('fixed knockout semifinals pair 1v3 and 2v4', () {
    final plan = scheduleKnockout(
      ['S1', 'S2', 'S3', 'S4'],
      randomize: false,
    );
    final firstRound = plan.where((f) => f.round == 'Semi final').toList()
      ..sort((a, b) => a.fixtureOrder.compareTo(b.fixtureOrder));
    expect(firstRound.length, 2);
    expect(firstRound[0].teamA, 'S1');
    expect(firstRound[0].teamB, 'S3');
    expect(firstRound[1].teamA, 'S2');
    expect(firstRound[1].teamB, 'S4');
  });

  test('seeded 4-player knockout also uses 1v3 and 2v4 semis', () {
    final plan = scheduleKnockout(
      const [],
      seededEntrants: [
        const SeededEntrant(name: 'S1', seed: 1),
        const SeededEntrant(name: 'S2', seed: 2),
        const SeededEntrant(name: 'S3', seed: 3),
        const SeededEntrant(name: 'S4', seed: 4),
      ],
      random: Random(1),
    );
    final semis = plan.where((f) => f.round == 'Semi final').toList()
      ..sort((a, b) => a.fixtureOrder.compareTo(b.fixtureOrder));
    expect(semis.map((f) => '${f.teamA}-${f.teamB}').toList(), [
      'S1-S3',
      'S2-S4',
    ]);
  });

  test('random 4-player knockout still pairs draw positions 1v3 and 2v4', () {
    final slots = classicSeededKnockoutSlots(
      [
        const SeededEntrant(name: 'A', seed: 1),
        const SeededEntrant(name: 'B', seed: 2),
        const SeededEntrant(name: 'C', seed: 3),
        const SeededEntrant(name: 'D', seed: 4),
      ],
      Random(9),
    );
    expect(slots, ['A', 'C', 'B', 'D']);
  });

  test('standardSeedOrder places top seeds at fixed draw positions', () {
    // Draw of 8: 1→1, 2→8, 3→5, 4→4
    expect(standardSeedOrder(8), [1, 8, 5, 4, 3, 6, 7, 2]);

    // Draw of 16: 1→1, 2→16, 3→9, 4→8
    final d16 = standardSeedOrder(16);
    expect(d16, [1, 16, 9, 8, 5, 12, 13, 4, 3, 14, 11, 6, 7, 10, 15, 2]);
    expect(d16.indexOf(1) + 1, 1);
    expect(d16.indexOf(2) + 1, 16);
    expect(d16.indexOf(3) + 1, 9);
    expect(d16.indexOf(4) + 1, 8);

    void expectTopFour(int n) {
      final order = standardSeedOrder(n);
      expect(order.length, n);
      expect(order.indexOf(1) + 1, 1);
      expect(order.indexOf(2) + 1, n);
      expect(order.indexOf(3) + 1, n ~/ 2 + 1);
      expect(order.indexOf(4) + 1, n ~/ 2);
      // Opposite halves / quarters for the final path.
      expect(order.indexOf(1) < n ~/ 2, isTrue);
      expect(order.indexOf(2) >= n ~/ 2, isTrue);
      final q = (int seed) => order.indexOf(seed) ~/ (n ~/ 4);
      expect(q(1), isNot(q(2)));
      expect(q(3), isNot(q(4)));
      expect(q(1), isNot(q(4)));
      expect(q(2), isNot(q(3)));
    }

    for (final n in [16, 32, 64, 128, 256, 512]) {
      expectTopFour(n);
    }
  });

  test('classic seeded knockout: seed 1 vs seed 2 only in final path', () {
    final plan = scheduleKnockout(
      const [],
      seededEntrants: [
        for (var i = 1; i <= 8; i++) SeededEntrant(name: 'S$i', seed: i),
      ],
      random: Random(1),
    );
    final r16 = plan.where((f) => f.round == 'Quarter final').toList()
      ..sort((a, b) => a.fixtureOrder.compareTo(b.fixtureOrder));
    // Fixed order [1,8,5,4,3,6,7,2]: 1v8, 5v4, 3v6, 7v2
    expect(r16.map((f) => '${f.teamA}-${f.teamB}').toList(), [
      'S1-S8',
      'S5-S4',
      'S3-S6',
      'S7-S2',
    ]);
  });

  test('classic seeded knockout pads byes for non power-of-two fields', () {
    final slots = classicSeededKnockoutSlots(
      [
        const SeededEntrant(name: 'A', seed: 1),
        const SeededEntrant(name: 'B', seed: 2),
        const SeededEntrant(name: 'C', seed: 3),
        const SeededEntrant(name: 'D'),
        const SeededEntrant(name: 'E'),
      ],
      Random(3),
    );
    expect(slots.length, 8);
    expect(slots.where((s) => s == 'BYE').length, 3);
    // Seed 1 at position 1; seed 2 at position 8 ([1,8,5,4,3,6,7,2]).
    expect(slots[0], 'A');
    expect(slots[7], 'B');
  });

  test('16-team fixed knockout uses top/bottom seed positions', () {
    final plan = scheduleKnockout(
      [for (var i = 1; i <= 16; i++) 'T$i'],
      randomize: false,
    );
    final r16 = plan.where((f) => f.round == 'Round of 16').toList()
      ..sort((a, b) => a.fixtureOrder.compareTo(b.fixtureOrder));
    // Order [1,16,9,8,5,12,13,4,3,14,11,6,7,10,15,2]
    expect(r16.map((f) => '${f.teamA}-${f.teamB}').toList(), [
      'T1-T16',
      'T9-T8',
      'T5-T12',
      'T13-T4',
      'T3-T14',
      'T11-T6',
      'T7-T10',
      'T15-T2',
    ]);
  });

  test('16-team knockout creates 8 R16 and 4 distinct quarterfinals', () {
    final plan = scheduleKnockout(
      [for (var i = 1; i <= 16; i++) 'T$i'],
      randomize: false,
    );
    final r16 = plan.where((f) => f.round == 'Round of 16').toList();
    final qf = plan.where((f) => f.round == 'Quarter final').toList();
    expect(r16.length, 8);
    expect(qf.length, 4);
    expect(qf.every((f) => f.teamA == 'TBD' && f.teamB == 'TBD'), isTrue);
    for (final fx in r16) {
      expect(fx.knockoutNextKey, isNotNull);
      expect(qf.map((q) => q.key), contains(fx.knockoutNextKey));
    }
    final nextKeys = r16.map((f) => f.knockoutNextKey).toSet();
    expect(nextKeys.length, 4);
  });

  test('group of 4 round 1 is 1v3 and 2v4', () {
    final plan = scheduleRoundRobinPool(
      entrants: ['P1', 'P2', 'P3', 'P4'],
      format: TournamentFormat.roundRobin,
      legs: 1,
      groupLabel: 'A',
      groupId: 'A',
      orderOffset: 0,
      random: Random(1), // still shuffles, then applies pairing on that order
    );
    // With Random(1), capture the shuffled order by regenerating shuffle.
    final order = shuffledEntrants(['P1', 'P2', 'P3', 'P4'], Random(1));
    final round1 = plan
        .where((f) => f.round.contains('Round 1'))
        .toList()
      ..sort((a, b) => a.fixtureOrder.compareTo(b.fixtureOrder));
    expect(round1.length, 2);
    expect(round1[0].teamA, order[0]);
    expect(round1[0].teamB, order[2]);
    expect(round1[1].teamA, order[1]);
    expect(round1[1].teamB, order[3]);
  });

  test('group of 4 still schedules all 6 unique matches', () {
    final plan = scheduleRoundRobinPool(
      entrants: ['P1', 'P2', 'P3', 'P4'],
      format: TournamentFormat.roundRobin,
      legs: 1,
      groupLabel: 'A',
      groupId: 'A',
      orderOffset: 0,
      random: Random(7),
    );
    expect(plan.length, 6);
    final pairs = {
      for (final f in plan)
        ([f.teamA, f.teamB]..sort()).join('|'),
    };
    expect(pairs.length, 6);
  });
}
