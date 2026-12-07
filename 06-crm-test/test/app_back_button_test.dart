import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sportsone/state/app_state.dart';
import 'package:sportsone/widgets/app_shell.dart';

void main() {
  tearDown(() {
    AppBackButton.debugResetBackGuard();
    AppState.instance.debugStopLocalPoll();
  });

  group('parentPath', () {
    test('returns section parents for deep links', () {
      expect(AppBackButton.parentPath('/'), '/');
      expect(AppBackButton.parentPath('/tournaments'), '/');
      expect(AppBackButton.parentPath('/tournament/t1'), '/tournaments');
      expect(AppBackButton.parentPath('/tournament/t1/hub'), '/tournament/t1');
      expect(AppBackButton.parentPath('/live'), '/');
      expect(AppBackButton.parentPath('/live/t1'), '/live');
      expect(AppBackButton.parentPath('/match/m1'), '/live');
      expect(AppBackButton.parentPath('/organizer'), '/');
      expect(AppBackButton.parentPath('/organizer/manage/t1'), '/organizer');
      expect(
        AppBackButton.parentPath('/organizer/select-sport'),
        '/organizer',
      );
      expect(
        AppBackButton.parentPath('/organizer/create'),
        '/organizer/select-sport',
      );
      expect(AppBackButton.parentPath('/login'), '/');
      expect(AppBackButton.parentPath('/profile'), '/');
      expect(AppBackButton.parentPath('/support'), '/');
      expect(AppBackButton.parentPath('/leaderboard'), '/');
    });
  });

  testWidgets('back falls back when there is no stack or browser history',
      (tester) async {
    final router = GoRouter(
      initialLocation: '/tournament/demo',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) => const Scaffold(body: Text('home')),
        ),
        GoRoute(
          path: '/tournaments',
          builder: (_, __) => const Scaffold(body: Text('tournaments')),
        ),
        GoRoute(
          path: '/tournament/:id',
          builder: (_, __) => Scaffold(
            appBar: AppBar(
              leading: const AppBackButton(color: Colors.black),
            ),
            body: const Text('detail'),
          ),
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('detail'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text('tournaments'), findsOneWidget);
    expect(router.state.uri.path, '/tournaments');
  });

  testWidgets('back respects an explicit fallback', (tester) async {
    final router = GoRouter(
      initialLocation: '/match/m1',
      routes: [
        GoRoute(
          path: '/live/t1',
          builder: (_, __) => const Scaffold(body: Text('live-tourney')),
        ),
        GoRoute(
          path: '/match/:id',
          builder: (context, _) => Scaffold(
            body: IconButton(
              tooltip: 'Back',
              onPressed: () => AppBackButton.goBack(
                context,
                fallback: '/live/t1',
              ),
              icon: const Icon(Icons.arrow_back),
            ),
          ),
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text('live-tourney'), findsOneWidget);
    expect(router.state.uri.path, '/live/t1');
  });

  testWidgets('rapid double taps only navigate once', (tester) async {
    var tapsHandled = 0;
    final router = GoRouter(
      initialLocation: '/a',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, __) {
            tapsHandled++;
            return const Scaffold(body: Text('home'));
          },
        ),
        GoRoute(
          path: '/a',
          builder: (context, _) => Scaffold(
            body: IconButton(
              tooltip: 'Back',
              onPressed: () => AppBackButton.goBack(context, fallback: '/'),
              icon: const Icon(Icons.arrow_back),
            ),
          ),
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Back'));
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text('home'), findsOneWidget);
    expect(tapsHandled, 1);
  });

  testWidgets('navbar back is large enough on a phone', (tester) async {
    AppState.instance.debugStopLocalPoll();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final router = GoRouter(
      initialLocation: '/support',
      routes: [
        GoRoute(path: '/', builder: (_, __) => const SizedBox.shrink()),
        GoRoute(
          path: '/support',
          builder: (_, __) => const AppScaffold(
            body: Text('support'),
          ),
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();

    final size = tester.getSize(find.byTooltip('Back'));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
    AppState.instance.debugStopLocalPoll();
  });
}
