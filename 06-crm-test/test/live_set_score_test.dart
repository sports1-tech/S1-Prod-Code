import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/models/tournament_models.dart';

LiveMatch match({
  required LiveMatchStatus status,
  List<(int, int)> periods = const [],
  int scoreA = 0,
  int scoreB = 0,
}) {
  return LiveMatch(
    id: 'm1',
    tournamentId: 't1',
    teamA: 'A',
    teamB: 'B',
    round: 'Final',
    startTime: DateTime.utc(2026, 1, 1),
    status: status,
    scoreA: scoreA,
    scoreB: scoreB,
    periods: periods,
    pointsToWin: 21,
    deuceEnabled: true,
    deuceCap: 30,
  );
}

void main() {
  test('live set wins and current game sit next to completed sets', () {
    final m = match(
      status: LiveMatchStatus.live,
      periods: const [(21, 19), (18, 21)],
      scoreA: 14,
      scoreB: 11,
    );
    expect(m.liveSetsA, 1);
    expect(m.liveSetsB, 1);
    expect(m.setScoresForDisplay, [(21, 19), (18, 21), (14, 11)]);
  });

  test('a just-won set counts in 2–1 before Next Set is tapped', () {
    final m = match(
      status: LiveMatchStatus.live,
      periods: const [(21, 19)],
      scoreA: 21,
      scoreB: 15,
    );
    expect(m.currentGameComplete, isTrue);
    expect(m.liveSetsA, 2);
    expect(m.liveSetsB, 0);
  });
}
