import 'package:flutter_test/flutter_test.dart';

import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/state/app_state.dart';

void main() {
  test('swapCourtSides moves players and scores to opposite ends', () {
    final state = AppState.instance;
    final mid = 'M_SIDE_SWAP_TEST';
    state.matches.removeWhere((m) => m.id == mid);
    state.matches.add(
      LiveMatch(
        id: mid,
        tournamentId: 'T_SIDE',
        teamA: 'Alpha',
        teamB: 'Beta',
        round: 'SF',
        startTime: DateTime(2026),
        status: LiveMatchStatus.live,
        category: LeaderboardCategory.mensSingles,
        scoreA: 11,
        scoreB: 7,
        serverSideA: true,
        serverSideAInitial: true,
        playedStartedAt: DateTime.utc(2026),
      ),
    );

    final err = state.swapCourtSides(mid);
    expect(err, isNull);
    final m = state.matchById(mid)!;
    expect(m.teamA, 'Beta');
    expect(m.teamB, 'Alpha');
    expect(m.scoreA, 7);
    expect(m.scoreB, 11);
    expect(m.serverSideA, isFalse);

    state.matches.removeWhere((m) => m.id == mid);
  });
}
