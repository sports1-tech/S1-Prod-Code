import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/sync/session_store.dart';
import 'package:sportsone/widgets/organizer_tour.dart';

void main() {
  testWidgets('organiser tour plays slowly and waits for Next', (tester) async {
    SessionStore.clear('organizer_tour_v4');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showOrganizerTour(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pump();

    expect(find.text('1 / 7'), findsOneWidget);
    expect(find.text('Fill the form'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('City Open'), findsNothing);

    await tester.pump(const Duration(seconds: 4));
    expect(find.text('1 / 7'), findsOneWidget);
    expect(find.text('City Open'), findsOneWidget);
    expect(find.text('Add players'), findsNothing);

    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(find.text('2 / 7'), findsOneWidget);
    expect(find.text('Choose categories'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(find.text('3 / 7'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(find.text('4 / 7'), findsOneWidget);
    expect(find.text('Add players'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(find.text('7 / 7'), findsOneWidget);
    expect(find.text('Score it live'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pump();
    expect(find.text('Next'), findsNothing);
    expect(SessionStore.read('organizer_tour_v4'), 'done');
  });
}
