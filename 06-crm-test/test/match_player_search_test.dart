import 'package:flutter_test/flutter_test.dart';

import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/utils/match_player_search.dart';

void main() {
  LiveMatch singles() => LiveMatch(
        id: 'm1',
        tournamentId: 't1',
        teamA: 'Aarav Shah',
        teamB: 'Rohan Mehta',
        round: 'Round of 16',
        startTime: DateTime.utc(2026, 1, 1),
        status: LiveMatchStatus.upcoming,
      );

  LiveMatch doubles() => LiveMatch(
        id: 'm2',
        tournamentId: 't1',
        teamA: 'Asha / Bina',
        teamB: 'Chetna / Diya',
        round: 'Quarter final',
        startTime: DateTime.utc(2026, 1, 1),
        status: LiveMatchStatus.upcoming,
        category: LeaderboardCategory.womensDoubles,
      );

  test('empty query matches every fixture', () {
    expect(matchFeaturesPlayer(singles(), ''), isTrue);
    expect(matchFeaturesPlayer(singles(), '  '), isTrue);
  });

  test('finds a singles player on either side', () {
    expect(matchFeaturesPlayer(singles(), 'aarav'), isTrue);
    expect(matchFeaturesPlayer(singles(), 'Mehta'), isTrue);
    expect(matchFeaturesPlayer(singles(), 'Kabir'), isFalse);
  });

  test('finds a doubles partner by first name', () {
    expect(matchFeaturesPlayer(doubles(), 'bina'), isTrue);
    expect(matchFeaturesPlayer(doubles(), 'Diya'), isTrue);
    expect(matchFeaturesPlayer(doubles(), 'Aarav'), isFalse);
  });
}
