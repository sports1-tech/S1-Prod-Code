import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/widgets/venue_change_notice.dart';

Tournament _event({
  required String id,
  TournamentStatus status = TournamentStatus.upcoming,
  DateTime? registrationCloses,
}) {
  final start = DateTime(2026, 11, 1);
  return Tournament(
    id: id,
    name: 'Shuttle Fest 1.0',
    sport: Sport.badminton,
    location: 'Mumbai',
    start: start,
    end: start,
    format: TournamentFormat.knockout,
    maxParticipants: 32,
    entryFee: 1500,
    description: 'Test',
    organizerId: 'host',
    organizerName: 'Host',
    status: status,
    registrationCloses: registrationCloses ?? DateTime(2026, 10, 28, 23, 59),
  );
}

void main() {
  test('held tournament does not accept registration', () {
    final held = _event(id: 'Thn2cz6oed4k9');
    expect(held.acceptsRegistration, isFalse);
  });

  test('another upcoming tournament still accepts registration', () {
    final open = _event(
      id: 'other',
      registrationCloses: DateTime.now().add(const Duration(days: 3)),
    );
    expect(open.acceptsRegistration, isTrue);
  });

  test('past deadline stays closed', () {
    final closed = _event(
      id: 'other',
      registrationCloses: DateTime.now().subtract(const Duration(hours: 1)),
    );
    expect(closed.acceptsRegistration, isFalse);
  });

  testWidgets('notice shows the message and closes on OK', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: VenueChangeNotice(
          tournamentId: 'Thn2cz6oed4k9',
          child: SizedBox.shrink(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Important Notice'), findsOneWidget);
    expect(
      find.textContaining('venues and tournament dates'),
      findsOneWidget,
    );
    expect(find.text('OK'), findsOneWidget);

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Important Notice'), findsNothing);
  });

  testWidgets('other tournaments do not show the notice', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: VenueChangeNotice(
          tournamentId: 'other',
          child: Text('page'),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Important Notice'), findsNothing);
    expect(find.text('page'), findsOneWidget);
  });
}
