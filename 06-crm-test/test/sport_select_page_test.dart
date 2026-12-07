import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/pages/sport_select_page.dart';
import 'package:sportsone/state/app_state.dart';

GoRouter _router({String initial = '/organizer/select-sport'}) {
  return GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
        path: '/organizer/select-sport',
        builder: (context, state) => const SportSelectPage(),
      ),
      GoRoute(
        path: '/organizer/create',
        builder: (context, state) => Text(
          'create:${state.uri.queryParameters['sport']}',
        ),
      ),
      GoRoute(path: '/organizer', builder: (_, __) => const Text('host-home')),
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
}

void main() {
  test('live sports include badminton and cricket', () {
    expect(Sport.badminton.available, isTrue);
    expect(Sport.cricket.available, isTrue);
    expect(Sport.liveSports, containsAll([Sport.badminton, Sport.cricket]));
  });

  testWidgets('sport select shows badminton and cricket', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(AppState.instance.debugStopLocalPoll);

    final router = _router();
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();

    expect(find.text('Host a tournament'), findsOneWidget);
    expect(find.text('Badminton'), findsOneWidget);
    expect(find.text('Cricket'), findsOneWidget);
    expect(find.textContaining('ODI, Test, T20, T10 & T5'), findsOneWidget);
    AppState.instance.debugStopLocalPoll();
  });

  testWidgets('choosing cricket opens the cricket create flow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(AppState.instance.debugStopLocalPoll);

    final router = _router();
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();

    await tester.tap(find.text('Cricket'));
    await tester.pumpAndSettle();
    expect(find.text('create:cricket'), findsOneWidget);
    AppState.instance.debugStopLocalPoll();
  });

  testWidgets('choosing badminton opens the badminton create flow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(AppState.instance.debugStopLocalPoll);

    final router = _router();
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();

    await tester.tap(find.text('Badminton'));
    await tester.pumpAndSettle();
    expect(find.text('create:badminton'), findsOneWidget);
    AppState.instance.debugStopLocalPoll();
  });
}
