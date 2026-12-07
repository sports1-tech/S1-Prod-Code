import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/utils/leaderboard.dart';

LiveMatch _finished(String id, String tid, String a, String b) => LiveMatch(
      id: id,
      tournamentId: tid,
      teamA: a,
      teamB: b,
      round: 'R1',
      startTime: DateTime(2026, 9, 1),
      status: LiveMatchStatus.finished,
      periods: const [(21, 10), (21, 12)],
    );

void main() {
  final matches = [
    _finished('m1', 'T1', 'Yash', 'Rohan'),
    _finished('m2', 'T2', 'Yash', 'Kabir'),
    _finished('m3', 'T3', 'yash ', 'Neil'),
  ];

  // T1 and T3 Yash are the same Google account; T2 Yash is someone else.
  String identity(LiveMatch m, String name) {
    final n = name.trim().toLowerCase();
    if (n == 'yash') {
      return m.tournamentId == 'T2' ? 'uid:yash-b' : 'uid:yash-a';
    }
    return 'name:$n';
  }

  test('players who share a name stay separate by account', () {
    final rows = computeOverallLeaderboard(
      matches: matches,
      identity: identity,
    );
    final yash = rows.where((r) => r.playerName.trim() == 'Yash').toList();
    expect(yash.map((r) => r.playerKey).toSet(), {'uid:yash-a', 'uid:yash-b'});
    expect(
      rows.firstWhere((r) => r.playerKey == 'uid:yash-a').totalPoints,
      2,
    );
    expect(
      rows.firstWhere((r) => r.playerKey == 'uid:yash-b').totalPoints,
      1,
    );
  });

  test('history follows the account, not the name', () {
    final history = computePlayerMatchHistory(
      matches: matches,
      playerKey: 'uid:yash-b',
      tournamentNames: const {'T2': 'Pune Open'},
      identity: identity,
    );
    expect(history.map((r) => r.tournamentId), ['T2']);
  });

  test('without accounts, names still merge as before', () {
    final rows = computeOverallLeaderboard(matches: matches);
    expect(
      rows.firstWhere((r) => r.playerKey == 'name:yash').totalPoints,
      3,
    );
  });
}
