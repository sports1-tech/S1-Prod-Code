import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/widgets/organizer_story.dart';

void main() {
  testWidgets('arrows change the organiser slides and scrolling does not',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: const [
              OrganizerStory(),
              SizedBox(height: 800),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('1  Create'), findsOneWidget);
    expect(find.text('Tournament details'), findsOneWidget);
    expect(find.text('LIVE'), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pump();
    expect(find.text('1  Create'), findsOneWidget);
    expect(find.text('LIVE'), findsNothing);

    tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position
        .jumpTo(0);
    await tester.pump();
    await tester.tap(find.byTooltip('Next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('2  Registrations'), findsOneWidget);
    expect(find.text('LIVE'), findsNothing);

    await tester.tap(find.byTooltip('Next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('3  Draw'), findsOneWidget);

    await tester.tap(find.byTooltip('Next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('4  Live score'), findsOneWidget);
    expect(find.text('LIVE'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('3  Draw'), findsOneWidget);
    expect(find.text('LIVE'), findsNothing);
  });
}
