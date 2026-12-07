import 'package:flutter_test/flutter_test.dart';

import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/utils/bwf_serve.dart';

void main() {
  LiveMatch singles() => LiveMatch(
        id: 'M1',
        tournamentId: 'T1',
        teamA: 'Alpha',
        teamB: 'Beta',
        round: 'SF',
        startTime: DateTime(2026),
        status: LiveMatchStatus.live,
        category: LeaderboardCategory.mensSingles,
      );

  LiveMatch doubles() => LiveMatch(
        id: 'M2',
        tournamentId: 'T1',
        teamA: 'A1 / A2',
        teamB: 'B1 / B2',
        round: 'SF',
        startTime: DateTime(2026),
        status: LiveMatchStatus.live,
        category: LeaderboardCategory.mensDoubles,
      );

  test('singles: server keeps serve after winning the rally', () {
    final m = singles()..scoreA = 1;
    final before = const BwfServeState(serverSideA: true);
    final after = applyRallyToServe(before: before, match: m, pointToA: true);
    expect(after.serverSideA, isTrue);
  });

  test('singles: service over when receiver wins the rally', () {
    final m = singles()..scoreB = 1;
    final before = const BwfServeState(serverSideA: true);
    final after = applyRallyToServe(before: before, match: m, pointToA: false);
    expect(after.serverSideA, isFalse);
  });

  test('singles: even score serves from right court', () {
    final m = singles()
      ..scoreA = 4
      ..serverSideA = true;
    final serve = const BwfServeState(serverSideA: true);
    expect(serve.servingCourt(m), ServeCourt.right);
    m.scoreA = 5;
    expect(serve.servingCourt(m), ServeCourt.left);
  });

  test('doubles: serving pair swaps courts after they win a point', () {
    final m = doubles()..scoreA = 1;
    final before = const BwfServeState(
      serverSideA: true,
      sideARightPlayer: 'A1',
      sideBRightPlayer: 'B1',
    );
    final after = applyRallyToServe(before: before, match: m, pointToA: true);
    expect(after.serverSideA, isTrue);
    expect(after.sideARightPlayer, 'A2');
    expect(after.sideBRightPlayer, 'B1');
  });

  test('doubles: service over does not swap courts', () {
    final m = doubles()..scoreB = 1;
    final before = const BwfServeState(
      serverSideA: true,
      sideARightPlayer: 'A1',
      sideBRightPlayer: 'B1',
    );
    final after = applyRallyToServe(before: before, match: m, pointToA: false);
    expect(after.serverSideA, isFalse);
    expect(after.sideARightPlayer, 'A1');
    expect(after.sideBRightPlayer, 'B1');
  });

  test('next game: previous winner serves first', () {
    final m = singles();
    final serve = serveStateForNextGame(match: m, previousGameWonByA: false);
    expect(serve.serverSideA, isFalse);
  });

  test('recomputeServeState follows point log for singles', () {
    final m = singles()
      ..serverSideAInitial = true
      ..scoreA = 1
      ..scoreB = 1
      ..pointLog.addAll([
        MatchPointEvent(
          at: DateTime.utc(2026),
          sideA: true,
          scoreA: 1,
          scoreB: 0,
          gameNumber: 1,
        ),
        MatchPointEvent(
          at: DateTime.utc(2026, 1, 1, 0, 0, 1),
          sideA: false,
          scoreA: 1,
          scoreB: 1,
          gameNumber: 1,
        ),
      ]);
    final serve = recomputeServeState(m);
    // A served, A scored (keep), B scored (service over → B serves)
    expect(serve.serverSideA, isFalse);
  });

  test('doubles: even score server is right-court player, receiver is diagonal', () {
    final m = doubles();
    final serve = const BwfServeState(
      serverSideA: true,
      sideARightPlayer: 'A1',
      sideBRightPlayer: 'B1',
    );
    expect(serve.currentServerName(m), 'A1');
    expect(serve.currentReceiverName(m), 'B1');
    expect(serve.isServer(m, 'A1'), isTrue);
    expect(serve.isReceiver(m, 'B1'), isTrue);
    expect(serve.leftPlayerOnSide(m, sideA: true), 'A2');
    expect(serve.rightPlayerOnSide(m, sideA: false), 'B1');
  });

  test('doubles: odd score server is left-court player', () {
    final m = doubles()..scoreA = 1;
    final serve = const BwfServeState(
      serverSideA: true,
      sideARightPlayer: 'A1',
      sideBRightPlayer: 'B1',
    );
    expect(serve.currentServerName(m), 'A2');
    expect(serve.currentReceiverName(m), 'B2');
  });

  test('join and split doubles names', () {
    expect(LiveMatch.joinDoublesSide('A1', 'A2'), 'A1 / A2');
    expect(LiveMatch.splitSideNames('A1 & A2'), ['A1', 'A2']);
    expect(LiveMatch.displayNamesOnSide('A1 / A2'), ['A1', 'A2']);
    expect(LiveMatch.sideContainsPlayer('A1 / A2', 'A2'), isTrue);
  });
}
