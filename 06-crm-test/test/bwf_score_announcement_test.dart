import 'package:flutter_test/flutter_test.dart';

import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/utils/bwf_score_announcement.dart';

void main() {
  LiveMatch base({int a = 0, int b = 0}) => LiveMatch(
        id: 'M1',
        tournamentId: 'T1',
        teamA: 'Alpha',
        teamB: 'Beta',
        round: 'Final',
        startTime: DateTime(2026),
        status: LiveMatchStatus.live,
        scoreA: a,
        scoreB: b,
      );

  test('announcement at love all', () {
    expect(
      bwfScoreAnnouncement(base(), serverSideA: true),
      'Love all',
    );
  });

  test('announcement when tied', () {
    expect(
      bwfScoreAnnouncement(base(a: 5, b: 5), serverSideA: true),
      '5 all',
    );
  });

  test('announcement with server score first', () {
    expect(
      bwfScoreAnnouncement(base(a: 15, b: 12), serverSideA: true),
      '15 – 12',
    );
    expect(
      bwfScoreAnnouncement(base(a: 15, b: 12), serverSideA: false),
      '12 – 15',
    );
  });

  test('serve passes to receiver after lost rally', () {
    final m = base();
    expect(inferServingSideA(m, const []), isTrue);
    expect(inferServingSideA(m, const [true]), isTrue);
    expect(inferServingSideA(m, const [false]), isFalse);
    expect(inferServingSideA(m, const [false, false]), isFalse);
    expect(inferServingSideA(m, const [false, true]), isTrue);
  });
}
