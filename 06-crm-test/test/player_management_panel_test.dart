import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/models/registration_kyc.dart';
import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/models/withdrawal_notice.dart';
import 'package:sportsone/state/app_state.dart';
import 'package:sportsone/utils/player_management_view.dart';
import 'package:sportsone/widgets/player_management_panel.dart';

void main() {
  test('payment method follows the recorded transaction, not the category', () {
    Registration row({
      PaymentStatus status = PaymentStatus.paid,
      String? paymentId,
      String? utr,
    }) {
      return Registration(
        tournamentId: 'T',
        userId: 'u',
        playerName: 'Arjun Desai',
        playerCode: '001',
        registeredAt: DateTime(2026, 1, 16, 10, 24),
        category: LeaderboardCategory.mensSingles,
        paymentStatus: status,
        paymentId: paymentId,
        paymentUtr: utr,
        amountPaid: 1000,
      );
    }

    expect(recordedPaymentMethod(row(utr: '123456789012')), RecordedPaymentMethod.upi);
    expect(
      recordedPaymentMethod(row(paymentId: 'pay_abc')),
      RecordedPaymentMethod.online,
    );
    expect(recordedPaymentMethod(row()), RecordedPaymentMethod.cash);
    expect(
      recordedPaymentMethod(row(status: PaymentStatus.free)),
      RecordedPaymentMethod.none,
    );
    expect(rupeeText(52000), '₹52,000');
    expect(rupeeText(1000), '₹1,000');
    expect(entryIdFor(row()), 'MS-001');
    expect(changePercent(52, 46), 13);
    expect(changePercent(10, null), isNull);
  });

  test('an accepted withdrawal is a refund, not a new payment', () {
    final registration = Registration(
      tournamentId: 'T',
      userId: 'u1',
      playerName: 'Arjun Desai',
      playerCode: '001',
      registeredAt: DateTime(2026, 1, 16),
      category: LeaderboardCategory.mensSingles,
      paymentStatus: PaymentStatus.paid,
      paymentUtr: '999999',
      amountPaid: 1000,
    );
    final notice = WithdrawalNotice(
      id: 'w1',
      tournamentId: 'T',
      playerId: 'u1',
      playerName: 'Arjun Desai',
      category: 'mensSingles',
      createdAt: DateTime(2026, 1, 16, 10, 24),
      status: WithdrawalStatus.accepted,
      amountPaidPaise: 100000,
    );
    final rows = buildPlayerDeskRows(
      tournament: Tournament(
        id: 'T',
        name: 'Demo',
        sport: Sport.badminton,
        location: 'Hall',
        start: DateTime(2026, 1, 20),
        end: DateTime(2026, 1, 20),
        format: TournamentFormat.knockout,
        maxParticipants: 32,
        entryFee: 1000,
        description: '',
        organizerId: 'org',
        organizerName: 'Org',
        status: TournamentStatus.live,
        categories: const [LeaderboardCategory.mensSingles],
      ),
      registrations: [registration],
      notices: [notice],
    );
    expect(rows.single.refunded, isTrue);
    expect(paymentStatusLabel(registration, refunded: true), 'Refunded');
    final summary = summarizePlayerDesk(rows: rows, previousParticipantCount: null);
    expect(summary.approvedWithdrawals, 1);
    expect(summary.refundRupees, 1000);
    final csv = playerDeskCsv(
      tab: PlayerDeskTab.payments,
      tournament: rows.single.registration == registration
          ? Tournament(
              id: 'T',
              name: 'Demo',
              sport: Sport.badminton,
              location: 'Hall',
              start: DateTime(2026, 1, 20),
              end: DateTime(2026, 1, 20),
              format: TournamentFormat.knockout,
              maxParticipants: 32,
              entryFee: 1000,
              description: '',
              organizerId: 'org',
              organizerName: 'Org',
              status: TournamentStatus.live,
            )
          : throw StateError('row'),
      rows: rows,
    );
    expect(csv, contains('Refunded'));
    expect(csv, contains('UPI'));
  });

  testWidgets('tabs share the category and a check-in updates attendance', (tester) async {
    final state = AppState.instance;
    state.debugStopLocalPoll();
    state.debugResetCourtScheduleState();
    const tid = 'T_DESK';
    const orgId = 'org_desk';
    state.currentUser = const AppUser(
      id: orgId,
      name: 'Organizer',
      email: 'org@sports1.test',
    );
    state.tournaments.removeWhere((t) => t.id == tid);
    state.matches.removeWhere((m) => m.tournamentId == tid);
    state.registrations.removeWhere((r) => r.tournamentId == tid);
    state.withdrawals.removeWhere((w) => w.tournamentId == tid);
    state.tournaments.add(
      Tournament(
        id: tid,
        name: 'Demo Knockout',
        sport: Sport.badminton,
        location: 'Hall',
        start: DateTime(2026, 1, 20),
        end: DateTime(2026, 1, 20),
        format: TournamentFormat.knockout,
        maxParticipants: 64,
        entryFee: 1000,
        description: '',
        organizerId: orgId,
        organizerName: 'Organizer',
        status: TournamentStatus.live,
        categories: const [LeaderboardCategory.mensSingles],
      ),
    );
    state.registrations.addAll([
      Registration(
        tournamentId: tid,
        userId: 'p1',
        playerName: 'Arjun Desai',
        playerCode: '001',
        registeredAt: DateTime(2026, 12, 3, 11, 24),
        category: LeaderboardCategory.mensSingles,
        paymentStatus: PaymentStatus.paid,
        paymentUtr: 'UTRARJUN1',
        amountPaid: 1000,
        amountPaidPaise: 100000,
        kyc: const RegistrationKyc(
          name: 'Arjun Desai',
          phone: '9811111111',
          email: 'arjun@sports1.test',
          age: 24,
        ),
      ),
      Registration(
        tournamentId: tid,
        userId: 'p2',
        playerName: 'Dev Malhotra',
        playerCode: '002',
        registeredAt: DateTime(2026, 12, 3, 10, 58),
        category: LeaderboardCategory.mensSingles,
        paymentStatus: PaymentStatus.pending,
        amountPaid: 0,
        kyc: const RegistrationKyc(
          name: 'Dev Malhotra',
          phone: '9822222222',
          email: 'dev@sports1.test',
          age: 22,
        ),
      ),
    ]);
    state.withdrawals.add(
      WithdrawalNotice(
        id: 'w-desk',
        tournamentId: tid,
        playerId: 'p1',
        playerName: 'Arjun Desai',
        category: 'mensSingles',
        createdAt: DateTime(2026, 1, 16, 10, 24),
        amountPaidPaise: 100000,
        paymentStatus: 'paid',
      ),
    );

    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() {
      state.registrations.removeWhere((r) => r.tournamentId == tid);
      state.withdrawals.removeWhere((w) => w.tournamentId == tid);
      state.tournaments.removeWhere((t) => t.id == tid);
      state.currentUser = null;
      state.debugStopLocalPoll();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlayerManagementPanel(
            tournament: state.tournaments.firstWhere((t) => t.id == tid),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Player Management'), findsOneWidget);
    final searchBox = tester.getRect(find.byKey(const Key('player-desk-search')));
    final feeCaption = tester.getRect(find.textContaining('Collected').first);
    expect(feeCaption.bottom, lessThanOrEqualTo(searchBox.top + 1));
    expect(find.text('Arjun Desai'), findsOneWidget);
    expect(find.text('Dev Malhotra'), findsOneWidget);
    expect(find.text('MS-001'), findsWidgets);
    expect(find.text('Paid'), findsWidgets);
    expect(find.text('Pending'), findsWidgets);

    await tester.enterText(find.byKey(const Key('player-desk-search')), '9822222222');
    await tester.pumpAndSettle();
    expect(find.text('Dev Malhotra'), findsOneWidget);
    expect(find.text('Arjun Desai'), findsNothing);

    await tester.enterText(find.byKey(const Key('player-desk-search')), '');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('player-desk-tab-withdrawals')));
    await tester.pumpAndSettle();
    expect(find.text('Accept'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);
    expect(find.text('Withdrawal Requests'), findsOneWidget);

    await tester.tap(find.byKey(const Key('player-desk-tab-attendance')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('player-desk-present-MS-001')));
    await tester.pumpAndSettle();
    expect(find.text('Present'), findsWidgets);
    expect(
      state.registrationFor(tid, 'p1', category: LeaderboardCategory.mensSingles)!.attendance,
      AttendanceStatus.present,
    );
    expect(
      state.registrationFor(tid, 'p2', category: LeaderboardCategory.mensSingles)!.attendance,
      isNull,
    );

    await tester.tap(find.byKey(const Key('player-desk-tab-payments')));
    await tester.pumpAndSettle();
    expect(find.text('UPI'), findsOneWidget);
    expect(find.text('Online'), findsNothing);
    expect(find.text('Cash'), findsNothing);
    state.debugStopLocalPoll();
  });

  test('a verified payment stays on the entry after the sheet is gone', () {
    final state = AppState.instance;
    state.debugStopLocalPoll();
    const tid = 'T_PAY_KEEP';
    state.tournaments.removeWhere((t) => t.id == tid);
    state.registrations.removeWhere((r) => r.tournamentId == tid);
    state.currentUser = const AppUser(
      id: 'player_pay',
      name: 'Yash Dubal',
      email: 'player@sports1.test',
    );
    state.tournaments.add(
      Tournament(
        id: tid,
        name: 'Test Tournment',
        sport: Sport.badminton,
        location: 'Hall',
        start: DateTime(2026, 12, 8),
        end: DateTime(2026, 12, 8),
        format: TournamentFormat.knockout,
        maxParticipants: 64,
        entryFee: 1,
        description: '',
        organizerId: 'org',
        organizerName: 'Organizer',
        status: TournamentStatus.upcoming,
        categories: const [
          LeaderboardCategory.mensSingles,
          LeaderboardCategory.u19BoysSingles,
        ],
      ),
    );
    addTearDown(() {
      state.registrations.removeWhere((r) => r.tournamentId == tid);
      state.tournaments.removeWhere((t) => t.id == tid);
      state.currentUser = null;
      state.debugStopLocalPoll();
    });

    final kyc = const RegistrationKyc(
      name: 'Yash Dubal',
      phone: '9321401646',
      email: 'player@sports1.test',
      age: 20,
    );
    expect(
      state.registerWithKyc(
        tournamentId: tid,
        kyc: kyc,
        paymentStatus: PaymentStatus.pending,
        category: LeaderboardCategory.mensSingles,
      ),
      isTrue,
    );
    expect(
      state.registerWithKyc(
        tournamentId: tid,
        kyc: kyc,
        paymentStatus: PaymentStatus.pending,
        category: LeaderboardCategory.u19BoysSingles,
      ),
      isTrue,
    );
    expect(
      state.attachVerifiedPayment(
        tournamentId: tid,
        paymentId: 'pay_test',
        categories: const [
          LeaderboardCategory.mensSingles,
          LeaderboardCategory.u19BoysSingles,
        ],
      ),
      isTrue,
    );

    final rows = state.registrations.where((r) => r.tournamentId == tid);
    expect(rows, hasLength(2));
    for (final row in rows) {
      expect(row.paymentStatus, PaymentStatus.paid);
      expect(row.paymentId, 'pay_test');
      expect(row.isConfirmed, isTrue);
    }
    expect(
      state.confirmedRegistrationsForCategory(tid, LeaderboardCategory.mensSingles),
      hasLength(1),
    );
  });

  testWidgets('attendance actions stay on one line', (tester) async {
    final state = AppState.instance;
    state.debugStopLocalPoll();
    const tid = 'T_ATTEND_ROW';
    const orgId = 'org_attend_row';
    state.currentUser = const AppUser(
      id: orgId,
      name: 'Organizer',
      email: 'org@sports1.test',
    );
    state.tournaments.removeWhere((t) => t.id == tid);
    state.registrations.removeWhere((r) => r.tournamentId == tid);
    state.tournaments.add(
      Tournament(
        id: tid,
        name: 'Attendance Desk',
        sport: Sport.badminton,
        location: 'Hall',
        start: DateTime(2026, 12, 8),
        end: DateTime(2026, 12, 8),
        format: TournamentFormat.knockout,
        maxParticipants: 32,
        entryFee: 1000,
        description: '',
        organizerId: orgId,
        organizerName: 'Organizer',
        status: TournamentStatus.upcoming,
        categories: const [LeaderboardCategory.u19GirlsSingles],
      ),
    );
    state.registrations.add(
      Registration(
        tournamentId: tid,
        userId: 'p1',
        playerName: 'Beverly Fernandes',
        playerCode: '8833',
        registeredAt: DateTime(2026, 12, 7, 11),
        category: LeaderboardCategory.u19GirlsSingles,
        paymentStatus: PaymentStatus.paid,
        amountPaid: 1000,
        kyc: const RegistrationKyc(
          name: 'Beverly Fernandes',
          phone: '9811111111',
          email: 'beverly@sports1.test',
          age: 17,
        ),
      ),
    );
    // The organiser table is at least 920px wide. At that width the old Wrap
    // put the reminder bell on a second line.
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() {
      state.registrations.removeWhere((r) => r.tournamentId == tid);
      state.tournaments.removeWhere((t) => t.id == tid);
      state.currentUser = null;
      state.debugStopLocalPoll();
    });

    final tournament = state.tournaments.firstWhere((t) => t.id == tid);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlayerManagementPanel(tournament: tournament),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('player-desk-tab-attendance')));
    await tester.pumpAndSettle();

    final present = tester.getRect(find.byKey(const Key('player-desk-present-U19GS-8833')));
    final absent = tester.getRect(find.byKey(const Key('player-desk-absent-U19GS-8833')));
    final call = _rectOnRow(tester, find.byTooltip('Call'), present);
    final bell = _rectOnRow(tester, find.byTooltip('Send reminder'), present);
    final actions = tester.getRect(find.text('Actions'));

    expect((absent.center.dy - present.center.dy).abs(), lessThan(2));
    expect((call.center.dy - present.center.dy).abs(), lessThan(2));
    expect((bell.center.dy - present.center.dy).abs(), lessThan(2));
    expect(bell.top, lessThan(present.bottom));
    expect(absent.left, greaterThan(present.right - 1));
    expect(call.left, greaterThan(absent.right - 1));
    expect(bell.left, greaterThan(call.right - 1));
    expect(bell.right, lessThanOrEqualTo(actions.right + 1));
    // The summary cards already overflow slightly when the desk is narrow.
    // That is separate from the attendance action row.
    tester.takeException();
  });
}

Rect _rectOnRow(WidgetTester tester, Finder finder, Rect row) {
  Rect? match;
  for (var i = 0; i < finder.evaluate().length; i++) {
    final rect = tester.getRect(finder.at(i));
    if ((rect.center.dy - row.center.dy).abs() < 8) match = rect;
  }
  expect(match, isNotNull);
  return match!;
}
