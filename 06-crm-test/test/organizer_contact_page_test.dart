import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sportsone/pages/organizer_contact_page.dart';
import 'package:sportsone/state/app_state.dart';

void main() {
  testWidgets('host page is a scroll tour with steps', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(AppState.instance.debugStopLocalPoll);

    final router = GoRouter(
      initialLocation: '/organizer',
      routes: [
        GoRoute(
          path: '/organizer',
          builder: (context, state) => const OrganizerContactPage(),
        ),
        GoRoute(path: '/', builder: (context, state) => const SizedBox.shrink()),
        GoRoute(path: '/login', builder: (context, state) => const SizedBox.shrink()),
        GoRoute(path: '/tournaments', builder: (context, state) => const SizedBox.shrink()),
        GoRoute(path: '/leaderboard', builder: (context, state) => const SizedBox.shrink()),
        GoRoute(path: '/support', builder: (context, state) => const SizedBox.shrink()),
        GoRoute(path: '/privacy', builder: (context, state) => const SizedBox.shrink()),
        GoRoute(path: '/terms', builder: (context, state) => const SizedBox.shrink()),
        GoRoute(path: '/payments', builder: (context, state) => const SizedBox.shrink()),
        GoRoute(path: '/profile', builder: (context, state) => const SizedBox.shrink()),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();

    expect(find.text('79778 69282'), findsNothing);
    expect(find.textContaining('7977869282'), findsNothing);
    expect(find.textContaining('gmail'), findsNothing);
    expect(find.text('Set up'), findsWidgets);
    expect(find.text('Tournament Overview'), findsOneWidget);
    expect(find.text('WhatsApp'), findsOneWidget);
    expect(find.text('Call'), findsOneWidget);
    expect(find.text('Gmail'), findsOneWidget);
    expect(find.textContaining('@'), findsNothing);
    final width = tester.getSize(find.byType(Scaffold)).width;
    final whatsApp = tester.getTopLeft(find.text('WhatsApp'));
    final gmail = tester.getTopRight(find.text('Gmail'));
    expect(gmail.dx, greaterThan(whatsApp.dx));
    expect(gmail.dx, greaterThan(width - 48));
    expect(whatsApp.dy, lessThan(160));
    expect(find.byTooltip('Play walkthrough'), findsNothing);
    expect(find.text('City Open · Setup'), findsNothing);
    expect(find.textContaining('A partnership'), findsNothing);
    expect(find.text('Your Tournament'), findsNothing);

    final scroll = tester.widget<CustomScrollView>(find.byType(CustomScrollView)).controller!;
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    expect(find.text('WhatsApp'), findsOneWidget);
    expect(find.text('Call'), findsOneWidget);
    expect(find.text('Gmail'), findsOneWidget);
    expect(find.textContaining('@'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pump();
    scroll.jumpTo(0);
    await tester.pump();
    expect(find.text('Tournament Overview'), findsOneWidget);
    expect(find.text('Set up'), findsWidgets);
    final desktop = tester.getSize(find.byType(Scaffold)).width;
    final desktopGmail = tester.getTopRight(find.text('Gmail'));
    expect(desktopGmail.dx, greaterThan(desktop - 48));
    expect(tester.getTopLeft(find.text('WhatsApp')).dy, lessThan(160));
    expect(tester.takeException(), isNull);
    AppState.instance.debugStopLocalPoll();
  });
}
