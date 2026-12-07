import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/models/cricket_models.dart';
import 'package:sportsone/utils/cricket_scoring.dart';

void main() {
  test('format defaults overs', () {
    expect(CricketMatchFormat.t20.defaultOvers, 20);
    expect(CricketMatchFormat.t10.defaultOvers, 10);
    expect(CricketMatchFormat.t5.defaultOvers, 5);
    expect(CricketMatchFormat.odi.defaultOvers, 50);
    expect(CricketMatchFormat.test.defaultOvers, isNull);
  });

  test('legal ball increments and closes on wickets', () {
    final inn = CricketInnings(battingSideA: true);
    for (var i = 0; i < 10; i++) {
      final closed = CricketScoring.applyBall(
        innings: inn,
        event: CricketBallEvent(kind: CricketBallKind.wicket, isWicket: true),
        oversLimit: 20,
        ballsPerOver: 6,
        maxWickets: 10,
      );
      if (i < 9) {
        expect(closed, isFalse);
      } else {
        expect(closed, isTrue);
        expect(inn.allOut, isTrue);
      }
    }
    expect(inn.wickets, 10);
    expect(inn.ballsFaced, 10);
  });

  test('wide does not count as a ball but adds runs', () {
    final inn = CricketInnings(battingSideA: true);
    CricketScoring.applyBall(
      innings: inn,
      event: CricketBallEvent(kind: CricketBallKind.wide, runs: 1),
      oversLimit: 5,
      ballsPerOver: 6,
      maxWickets: 10,
    );
    expect(inn.runs, 1);
    expect(inn.ballsFaced, 0);
    expect(inn.extras, 1);
  });

  test('chase win finishes second innings', () {
    final first = CricketInnings(battingSideA: true, runs: 100);
    final chase = CricketScoring.startChaseInnings(
      first: first,
      oversLimit: 20,
    );
    expect(chase.target, 101);
    expect(chase.battingSideA, isFalse);
    CricketScoring.applyBall(
      innings: chase,
      event: CricketBallEvent(kind: CricketBallKind.run, runs: 6),
      oversLimit: 20,
      ballsPerOver: 6,
      maxWickets: 10,
    );
    // bump to target
    while (chase.runs < 101) {
      CricketScoring.applyBall(
        innings: chase,
        event: CricketBallEvent(kind: CricketBallKind.run, runs: 1),
        oversLimit: 20,
        ballsPerOver: 6,
        maxWickets: 10,
      );
    }
    expect(CricketScoring.chaseWon(chase), isTrue);
  });

  test('zero balls-per-over and zero wickets do not close the innings', () {
    final inn = CricketInnings(battingSideA: true);
    final closed = CricketScoring.applyBall(
      innings: inn,
      event: CricketBallEvent(kind: CricketBallKind.run, runs: 4),
      oversLimit: 20,
      ballsPerOver: 0,
      maxWickets: 0,
    );
    expect(closed, isFalse);
    expect(inn.runs, 4);
    expect(inn.oversComplete, isFalse);
    expect(inn.allOut, isFalse);
    expect(inn.scoreLine(ballsPerOver: 0), '4/0 (0.1)');
  });

  test('target of zero is not a chase win', () {
    final inn = CricketInnings(battingSideA: false, target: 0);
    final closed = CricketScoring.applyBall(
      innings: inn,
      event: CricketBallEvent(kind: CricketBallKind.run, runs: 0),
      oversLimit: 20,
      ballsPerOver: 6,
      maxWickets: 10,
    );
    expect(closed, isFalse);
    expect(CricketScoring.chaseWon(inn), isFalse);
  });

  test('innings saved as an RTDB map still decode', () {
    final state = CricketMatchState(
      innings: [
        CricketInnings(
          battingSideA: true,
          runs: 4,
          ballsFaced: 1,
          ballLog: [
            CricketBallEvent(kind: CricketBallKind.run, runs: 4),
          ],
        ),
      ],
    );
    final json = state.toJson();
    final innings = json['innings'] as List;
    final inn = Map<String, dynamic>.from(innings.first as Map);
    final log = inn['ballLog'] as List;
    inn['ballLog'] = {'0': log.first};
    json['innings'] = {'0': inn};
    final decoded = CricketMatchState.fromJson(json);
    expect(decoded.currentInnings.runs, 4);
    expect(decoded.currentInnings.ballLog, hasLength(1));
    expect(decoded.currentInnings.ballLog.first.runs, 4);
  });

  test('config serializes', () {
    final cfg = CricketTournamentConfig(
      matchFormat: CricketMatchFormat.t10,
      oversPerInnings: 10,
      categories: [CricketCategory.men, CricketCategory.open],
    );
    final round = CricketTournamentConfig.fromJson(cfg.toJson());
    expect(round.matchFormat, CricketMatchFormat.t10);
    expect(round.resolvedOvers, 10);
    expect(round.categories, contains(CricketCategory.men));
  });
}
