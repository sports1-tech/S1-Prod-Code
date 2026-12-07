import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sportsone/pages/create_cricket_tournament_page.dart';
import 'package:sportsone/state/app_state.dart';

void main() {
  testWidgets('cricket create uses match formats and editable overs',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(AppState.instance.debugStopLocalPoll);

    final router = GoRouter(
      initialLocation: '/organizer/create',
      routes: [
        GoRoute(
          path: '/organizer/create',
          builder: (_, __) => const CreateCricketTournamentPage(),
        ),
        GoRoute(
          path: '/organizer/select-sport',
          builder: (_, __) => const Text('sport-select'),
        ),
        GoRoute(path: '/organizer', builder: (_, __) => const SizedBox.shrink()),
        GoRoute(path: '/', builder: (_, __) => const SizedBox.shrink()),
        GoRoute(path: '/login', builder: (_, __) => const SizedBox.shrink()),
        GoRoute(path: '/tournaments', builder: (_, __) => const SizedBox.shrink()),
        GoRoute(path: '/leaderboard', builder: (_, __) => const SizedBox.shrink()),
        GoRoute(path: '/support', builder: (_, __) => const SizedBox.shrink()),
        GoRoute(path: '/privacy', builder: (_, __) => const SizedBox.shrink()),
        GoRoute(path: '/terms', builder: (_, __) => const SizedBox.shrink()),
        GoRoute(path: '/payments', builder: (_, __) => const SizedBox.shrink()),
        GoRoute(path: '/profile', builder: (_, __) => const SizedBox.shrink()),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();

    expect(find.text('Host Cricket Tournament'), findsOneWidget);
    expect(find.text('ODI'), findsOneWidget);
    expect(find.text('Test'), findsOneWidget);
    expect(find.text('T20'), findsOneWidget);
    expect(find.text('T10'), findsOneWidget);
    expect(find.text('T5'), findsOneWidget);
    expect(find.text('Tournament name *'), findsOneWidget);
    expect(find.textContaining('Singles'), findsNothing);

    final overs = tester.widget<TextField>(find.byType(TextField).first);
    expect(overs.controller?.text, '20');

    await tester.tap(find.text('T10'));
    await tester.pump();
    expect(overs.controller?.text, '10');

    await tester.tap(find.text('ODI'));
    await tester.pump();
    expect(overs.controller?.text, '50');

    await tester.enterText(find.byType(TextField).first, '8');
    await tester.pump();
    expect(overs.controller?.text, '8');
    AppState.instance.debugStopLocalPoll();
  });
}
