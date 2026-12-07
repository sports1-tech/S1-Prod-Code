import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/state/app_state.dart';
import 'package:sportsone/widgets/marketing_home.dart';

Tournament _homeEvent({
  required String id,
  required String name,
  required Sport sport,
  required TournamentStatus status,
  required DateTime start,
}) {
  return Tournament(
    id: id,
    name: name,
    sport: sport,
    location: 'Mumbai',
    start: start,
    end: start,
    format: TournamentFormat.knockout,
    maxParticipants: 32,
    entryFee: 0,
    description: 'Test',
    organizerId: 'u1',
    organizerName: 'Host',
    status: status,
  );
}

void main() {
  testWidgets('homepage builds on a phone and a desktop', (tester) async {
    AppState.instance.tournaments
      ..clear()
      ..addAll([
        _homeEvent(
          id: 'live',
          name: 'Harbour Open',
          sport: Sport.badminton,
          status: TournamentStatus.live,
          start: DateTime(2026, 12, 2),
        ),
        _homeEvent(
          id: 'up-1',
          name: 'City Cup',
          sport: Sport.badminton,
          status: TournamentStatus.upcoming,
          start: DateTime(2026, 11, 1),
        ),
        _homeEvent(
          id: 'up-2',
          name: 'West Open',
          sport: Sport.badminton,
          status: TournamentStatus.upcoming,
          start: DateTime(2026, 11, 8),
        ),
        _homeEvent(
          id: 'up-3',
          name: 'East Open',
          sport: Sport.badminton,
          status: TournamentStatus.upcoming,
          start: DateTime(2026, 11, 15),
        ),
        _homeEvent(
          id: 'up-4',
          name: 'Hidden Fifth',
          sport: Sport.badminton,
          status: TournamentStatus.upcoming,
          start: DateTime(2026, 11, 22),
        ),
        _homeEvent(
          id: 'cricket',
          name: 'Pitch Cup',
          sport: Sport.cricket,
          status: TournamentStatus.live,
          start: DateTime(2026, 11, 3),
        ),
      ]);
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(const MaterialApp(home: MarketingHome()));
    await tester.pump();
    expect(find.textContaining('Your Sports'), findsWidgets);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Tournaments'), findsOneWidget);
    expect(find.text('Host'), findsOneWidget);
    expect(find.text('Community'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpWidget(const MaterialApp(home: MarketingHome()));
    await tester.pump();
    expect(find.text('Host'), findsOneWidget);
    expect(find.text('Support'), findsOneWidget);
    final barWidth = tester.getSize(find.byType(MarketingHome)).width;
    expect(
      tester.getTopRight(find.byTooltip('Menu')).dx,
      greaterThan(barWidth - 56),
    );
    expect(
      tester.getTopRight(find.text('Support')).dx,
      greaterThan(barWidth * 0.75),
    );
    expect(find.text('Leaderboard'), findsNothing);
    expect(find.text('Live Scores'), findsNothing);
    expect(find.text('Log in / Register'), findsNothing);

    await tester.tap(find.byTooltip('Menu'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Leaderboard'), findsOneWidget);
    expect(find.text('Live Scores'), findsOneWidget);
    expect(find.text('My profile'), findsOneWidget);
    expect(find.text('Sign in'), findsWidgets);
    expect(find.text('Chembur Open Badminton Cup'), findsNothing);
    await tester.tapAt(const Offset(20, 200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    Future<void> tapSport(String name) async {
      final finder = find.text(name);
      await tester.ensureVisible(finder);
      await tester.drag(find.byType(ListView).first, const Offset(0, 140));
      await tester.pump();
      await tester.tap(finder);
      await tester.pump();
      // Sport taps animate the page down to Upcoming Tournaments.
      await tester.pump(const Duration(milliseconds: 900));
    }

    await tapSport('Cricket');
    expect(find.text('Pitch Cup'), findsOneWidget);
    expect(find.text('Upcoming Tournaments'), findsOneWidget);
    expect(find.text('Harbour Open'), findsNothing);
    expect(find.text('No Upcoming Tournament'), findsNothing);

    await tapSport('Badminton');
    expect(find.text('Harbour Open'), findsOneWidget);
    expect(find.text('City Cup'), findsOneWidget);
    expect(find.text('West Open'), findsOneWidget);
    expect(find.text('East Open'), findsOneWidget);
    expect(find.text('Hidden Fifth'), findsNothing);
    expect(find.text('Pitch Cup'), findsNothing);
    expect(find.text('No Upcoming Tournament'), findsNothing);
    expect(tester.takeException(), isNull);

    AppState.instance.tournaments.clear();
    AppState.instance.debugStopLocalPoll();
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('Explore Tournaments scrolls to Choose Your Sport smoothly',
      (tester) async {
    AppState.instance.tournaments.clear();
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpWidget(const MaterialApp(home: MarketingHome()));
    await tester.pump();

    final explore = find.text('Explore Tournaments  →');
    expect(explore, findsOneWidget);
    await tester.tap(explore);
    // Drive the animateTo toward Choose Your Sport without settling forever.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(tester.takeException(), isNull);

    final choose = find.text('Choose Your Sport');
    expect(choose, findsOneWidget);
    final chooseTop = tester.getTopLeft(choose).dy;
    // Section should sit under the sticky header, not still below the fold.
    expect(chooseTop, lessThan(220));
    expect(chooseTop, greaterThan(40));

    // Further home scrolling must stay exception-free (Why no longer rebuilds
    // its slide tree on every frame while it is off-screen).
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    AppState.instance.debugStopLocalPoll();
    await tester.binding.setSurfaceSize(null);
  });
}
