import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/models/tournament_models.dart';

void main() {
  test('keeps original open enum names for persisted data', () {
    expect(LeaderboardCategory.mensSingles.name, 'mensSingles');
    expect(LeaderboardCategory.mensDoubles.name, 'mensDoubles');
    expect(LeaderboardCategory.womensSingles.name, 'womensSingles');
    expect(LeaderboardCategory.womensDoubles.name, 'womensDoubles');
    expect(LeaderboardCategory.classicOpen, [
      LeaderboardCategory.mensSingles,
      LeaderboardCategory.mensDoubles,
      LeaderboardCategory.womensSingles,
      LeaderboardCategory.womensDoubles,
    ]);
  });

  test('open mixed and junior/veteran categories are available', () {
    expect(LeaderboardCategory.mixedDoubles.label, 'Open Mixed Doubles');
    expect(LeaderboardCategory.mensSingles.label, "Open Men's Singles");
    expect(LeaderboardCategory.u9BoysSingles.label, 'Under 9 Boys Singles');
    expect(LeaderboardCategory.u21MixedDoubles.label, 'Under 21 Mixed Doubles');
    expect(LeaderboardCategory.plus35MensSingles.label, "35+ Men's Singles");
    expect(LeaderboardCategory.plus70MixedDoubles.label, '70+ Mixed Doubles');
    expect(LeaderboardCategory.forFamily(CategoryFamily.open).length, 5);
    expect(LeaderboardCategory.forFamily(CategoryFamily.junior).length, 35);
    expect(LeaderboardCategory.forFamily(CategoryFamily.veteran).length, 40);
  });

  test('doubles includes mixed and junior/veteran doubles', () {
    expect(LeaderboardCategory.mensSingles.isDoubles, isFalse);
    expect(LeaderboardCategory.mixedDoubles.isDoubles, isTrue);
    expect(LeaderboardCategory.u15BoysDoubles.isDoubles, isTrue);
    expect(LeaderboardCategory.plus40WomensDoubles.isDoubles, isTrue);
    expect(LeaderboardCategory.u11GirlsSingles.isDoubles, isFalse);
  });

  test('parse falls back to mensSingles for unknown names', () {
    expect(
      LeaderboardCategoryX.parse('u13GirlsSingles'),
      LeaderboardCategory.u13GirlsSingles,
    );
    expect(
      LeaderboardCategoryX.parse('not-a-category'),
      LeaderboardCategory.mensSingles,
    );
  });
}
