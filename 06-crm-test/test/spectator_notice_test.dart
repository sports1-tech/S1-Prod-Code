import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/widgets/spectator_notice_overlay.dart';

void main() {
  LiveMatch match() => LiveMatch(
        id: 'm1',
        tournamentId: 't1',
        teamA: 'Rahul',
        teamB: 'Amit',
        round: 'Final',
        court: 'Court 1',
        startTime: DateTime(2026, 10, 3, 9),
        status: LiveMatchStatus.live,
      );

  Future<void> show(
    WidgetTester tester,
    LiveMatch match, {
    SpectatorNoticeAudience audience = SpectatorNoticeAudience.public,
  }) {
    return tester.pumpWidget(MaterialApp(
      home: SpectatorNoticeHost(
        matches: [match],
        audience: audience,
        child: const SizedBox.expand(),
      ),
    ));
  }

  testWidgets('injury notice shows as a compact toast for public viewers',
      (tester) async {
    final m = match();
    await show(tester, m);
    await tester.pump(const Duration(milliseconds: 900));

    m.noticeKind = 'injury';
    m.noticeText = 'Injury  ·  2:00';
    m.noticeAt = DateTime.now();
    await show(tester, m);
    await tester.pump();

    expect(find.textContaining('Injury  ·  2:00'), findsOneWidget);
    expect(find.text('Rahul  vs  Amit'), findsOneWidget);
    // Compact toast — not the old full-screen headline size.
    expect(find.byIcon(Icons.medical_services_outlined), findsOneWidget);
  });

  testWidgets('shuttle notices are hidden from public Watch Live viewers',
      (tester) async {
    final m = match();
    await show(tester, m, audience: SpectatorNoticeAudience.public);
    await tester.pump(const Duration(milliseconds: 900));

    m.noticeKind = 'shuttle';
    m.noticeText = 'Shuttle change  ·  #2';
    m.noticeAt = DateTime.now();
    await show(tester, m, audience: SpectatorNoticeAudience.public);
    await tester.pump();

    expect(find.textContaining('Shuttle change'), findsNothing);
  });

  testWidgets('shuttle notices still show on staff / organizer screens',
      (tester) async {
    final m = match();
    await show(tester, m, audience: SpectatorNoticeAudience.staff);
    await tester.pump(const Duration(milliseconds: 900));

    m.noticeKind = 'shuttle';
    m.noticeText = 'Shuttle change  ·  #2';
    m.noticeAt = DateTime.now();
    await show(tester, m, audience: SpectatorNoticeAudience.staff);
    await tester.pump();

    expect(find.textContaining('Shuttle change  ·  #2'), findsOneWidget);
  });

  testWidgets('tube notices are hidden from public viewers', (tester) async {
    final m = match();
    await show(tester, m);
    await tester.pump(const Duration(milliseconds: 900));

    m.noticeKind = 'tube';
    m.noticeText = 'New tube  ·  2/6';
    m.noticeAt = DateTime.now();
    await show(tester, m);
    await tester.pump();

    expect(find.textContaining('New tube'), findsNothing);
  });
}
