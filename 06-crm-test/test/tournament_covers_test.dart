import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/utils/tournament_covers.dart';

void main() {
  test('singles categories use one-player covers', () {
    expect(
      TournamentCovers.forCategory(LeaderboardCategory.mensSingles),
      TournamentCovers.smash,
    );
    expect(
      TournamentCovers.forCategory(LeaderboardCategory.u19BoysSingles),
      TournamentCovers.smash,
    );
    expect(
      TournamentCovers.forCategory(LeaderboardCategory.womensSingles),
      TournamentCovers.serve,
    );
  });

  test('doubles categories use pair / net covers', () {
    expect(
      TournamentCovers.forCategory(LeaderboardCategory.mensDoubles),
      TournamentCovers.doubles,
    );
    expect(
      TournamentCovers.forCategory(LeaderboardCategory.womensDoubles),
      TournamentCovers.doubles,
    );
    expect(
      TournamentCovers.forCategory(LeaderboardCategory.mixedDoubles),
      TournamentCovers.net,
    );
  });
}
