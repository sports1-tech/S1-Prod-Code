import 'package:flutter_test/flutter_test.dart';

import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/state/app_state.dart';

void main() {
  test('addPoint appends timestamped log; undo removes last rally', () {
    final state = AppState.instance;
    const mid = 'M-LOG-TEST';
    state.matches.add(
      LiveMatch(
        id: mid,
        tournamentId: 'T-test',
        teamA: 'Alpha',
        teamB: 'Beta',
        round: 'Round 1',
        startTime: DateTime(2026, 9, 1),
        status: LiveMatchStatus.upcoming,
      ),
    );

    state.startMatch(mid);
    expect(state.scoringPointLogFor(mid), isEmpty);

    state.addPoint(mid, toA: true);
    state.addPoint(mid, toA: true);
    state.addPoint(mid, toA: false);

    final log = state.scoringPointLogFor(mid);
    expect(log.length, 3);
    expect(log[0].scoreA, 1);
    expect(log[1].scoreA, 2);
    expect(log[2].scoreB, 1);
    expect(log[2].scoreA, 2);
    expect(log.every((e) => e.gameNumber == 1), isTrue);
    expect(log.first.at, isNotNull);

    state.undoPoint(mid);
    expect(state.scoringPointLogFor(mid).length, 2);
    expect(state.matchById(mid)!.scoreB, 0);

    state.addPoint(mid, toA: false);
    state.closePeriod(mid);
    state.addPoint(mid, toA: true);

    final afterSet = state.scoringPointLogFor(mid);
    expect(afterSet.length, 4);
    expect(afterSet.last.gameNumber, 2);
    expect(afterSet.last.scoreA, 1);
    expect(afterSet.last.scoreB, 0);

    state.matches.removeWhere((m) => m.id == mid);
  });
}
