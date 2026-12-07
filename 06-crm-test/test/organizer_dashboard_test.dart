import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/models/registration_kyc.dart';
import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/widgets/organizer_dashboard.dart';

Tournament _event() => Tournament(
      id: 'T1',
      name: 'City Open',
      sport: Sport.badminton,
      location: 'Pune',
      start: DateTime(2026, 10, 1),
      end: DateTime(2026, 10, 2),
      format: TournamentFormat.knockout,
      maxParticipants: 32,
      entryFee: 500,
      categoryFees: const {'womensSingles': 400},
      description: 'Test',
      organizerId: 'u1',
      organizerName: 'Host',
      status: TournamentStatus.upcoming,
    );

Registration _reg({
  required String name,
  required LeaderboardCategory category,
  required PaymentStatus status,
  int paidPaise = 0,
  int expectedPaise = 0,
  required DateTime at,
}) =>
    Registration(
      tournamentId: 'T1',
      userId: name,
      playerName: name,
      registeredAt: at,
      category: category,
      paymentStatus: status,
      amountPaidPaise: paidPaise,
      expectedAmountPaise: expectedPaise,
    );

void main() {
  testWidgets('dashboard totals follow category and payment filters',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1100, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: OrganizerDashboard(
              tournaments: [_event()],
              registrations: [
                _reg(
                  name: 'Asha',
                  category: LeaderboardCategory.mensSingles,
                  status: PaymentStatus.paid,
                  paidPaise: 50000,
                  at: DateTime(2026, 9, 2),
                ),
                _reg(
                  name: 'Dev',
                  category: LeaderboardCategory.mensSingles,
                  status: PaymentStatus.paid,
                  paidPaise: 50000,
                  at: DateTime(2026, 9, 3),
                ),
                _reg(
                  name: 'Mia',
                  category: LeaderboardCategory.mensSingles,
                  status: PaymentStatus.free,
                  at: DateTime(2026, 9, 1),
                ),
                _reg(
                  name: 'Ria',
                  category: LeaderboardCategory.womensSingles,
                  status: PaymentStatus.pending,
                  expectedPaise: 40000,
                  at: DateTime(2026, 9, 4),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('3'), findsWidgets);
    expect(find.text('₹1,000'), findsWidgets);
    expect(find.text('₹400'), findsWidgets);
    expect(find.text('Asha'), findsOneWidget);

    await tester.tap(find.text('WS'));
    await tester.pump();
    expect(find.text('Ria'), findsOneWidget);
    expect(find.text('Asha'), findsNothing);

    await tester.tap(find.text('Amount received'));
    await tester.pump();
    expect(find.text('No entries for this filter.'), findsOneWidget);
  });

  testWidgets('dashboard fits a phone width', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: OrganizerDashboard(
              tournaments: [_event()],
              registrations: [
                _reg(
                  name: 'Asha',
                  category: LeaderboardCategory.mensSingles,
                  status: PaymentStatus.paid,
                  paidPaise: 50000,
                  at: DateTime(2026, 9, 2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Dashboard'), findsOneWidget);
  });
}
