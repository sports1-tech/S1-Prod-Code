import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/state/app_state.dart';
import 'package:sportsone/widgets/participant_category_grid.dart';

Tournament _event({List<LeaderboardCategory>? starred}) => Tournament(
      id: 'star-test',
      name: 'Test Tournament',
      sport: Sport.badminton,
      location: 'Pune',
      start: DateTime(2026, 12, 8),
      end: DateTime(2026, 12, 9),
      format: TournamentFormat.knockout,
      maxParticipants: 32,
      entryFee: 0,
      description: 'Draws',
      organizerId: 'host',
      organizerName: 'Host',
      status: TournamentStatus.upcoming,
      categories: const [
        LeaderboardCategory.mensSingles,
        LeaderboardCategory.womensSingles,
        LeaderboardCategory.u19BoysSingles,
        LeaderboardCategory.u19GirlsSingles,
      ],
      fixtureStarredCategories: starred,
    );

void main() {
  test('no stars shows every category, any star limits the chips', () {
    const ordered = [
      LeaderboardCategory.mensSingles,
      LeaderboardCategory.womensSingles,
      LeaderboardCategory.u19BoysSingles,
    ];
    expect(
      participantCategoryChips(ordered: ordered, starred: const []),
      ordered,
    );
    expect(
      participantCategoryChips(
        ordered: ordered,
        starred: const [LeaderboardCategory.womensSingles],
      ),
      [LeaderboardCategory.womensSingles],
    );
    expect(
      participantCategoryChips(
        ordered: ordered,
        starred: const [
          LeaderboardCategory.u19BoysSingles,
          LeaderboardCategory.mensSingles,
        ],
      ),
      [
        LeaderboardCategory.mensSingles,
        LeaderboardCategory.u19BoysSingles,
      ],
    );
  });

  test('starring is saved on the loaded tournament', () {
    final tournament = _event();
    final state = AppState.instance;
    state.tournaments.add(tournament);
    addTearDown(() => state.tournaments.remove(tournament));

    expect(
      state.setFixtureStarredCategories(tournament.id, {
        LeaderboardCategory.womensSingles,
        LeaderboardCategory.mensSingles,
      }),
      isTrue,
    );
    expect(tournament.fixtureStarredCategories, [
      LeaderboardCategory.mensSingles,
      LeaderboardCategory.womensSingles,
    ]);

    expect(state.setFixtureStarredCategories(tournament.id, {}), isTrue);
    expect(tournament.fixtureStarredCategories, isEmpty);
    expect(state.setFixtureStarredCategories('missing', {}), isFalse);
  });

  testWidgets('a starred category is the only Participants by Category chip', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tournament = _event();
    var selected = LeaderboardCategory.mensSingles;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return ParticipantCategoryGrid(
                tournament: tournament,
                selectedCategory: selected,
                onCategorySelected: (category) =>
                    setState(() => selected = category),
                onAdd: (_) {},
                onEdit: (_) {},
                onRemove: (_) {},
              );
            },
          ),
        ),
      ),
    );

    expect(find.text('0 participants'), findsNWidgets(4));

    await tester
        .tap(find.byTooltip('Show under Participants by Category').at(1));
    await tester.pumpAndSettle();

    expect(find.text('0 participants'), findsOneWidget);
    expect(find.text('WS'), findsOneWidget);
    expect(find.text('MS'), findsNothing);
    expect(tournament.fixtureStarredCategories, [
      LeaderboardCategory.womensSingles,
    ]);

    await tester.tap(find.text('All Categories'));
    await tester.pumpAndSettle();
    expect(find.text('WS · Open Women\'s Singles'), findsWidgets);

    await tester
        .tap(find.byTooltip('Show under Participants by Category').first);
    await tester.pumpAndSettle();

    expect(find.text('0 participants'), findsNWidgets(2));
    expect(tournament.fixtureStarredCategories, [
      LeaderboardCategory.mensSingles,
      LeaderboardCategory.womensSingles,
    ]);
  });

  testWidgets('choosing a category still opens that participant list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tournament = _event();
    var selected = LeaderboardCategory.mensSingles;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return ParticipantCategoryGrid(
                tournament: tournament,
                selectedCategory: selected,
                onCategorySelected: (category) =>
                    setState(() => selected = category),
                onAdd: (_) {},
                onEdit: (_) {},
                onRemove: (_) {},
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('All Categories'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('U19 BS · Under 19 Boys Singles'));
    await tester.pumpAndSettle();

    expect(selected, LeaderboardCategory.u19BoysSingles);
    expect(find.text('U19 BS · Under 19 Boys Singles (0)'), findsOneWidget);
    expect(find.text('0 participants'), findsNWidgets(4));
  });
}
