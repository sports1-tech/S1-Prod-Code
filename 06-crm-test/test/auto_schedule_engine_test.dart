import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sportsone/models/auto_schedule_config.dart';
import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/state/app_state.dart';
import 'package:sportsone/utils/auto_schedule_engine.dart';
import 'package:sportsone/widgets/auto_schedule_dialog.dart';

void main() {
  LiveMatch match({
    required String id,
    required LeaderboardCategory category,
    required String teamA,
    required String teamB,
    required int order,
    String round = 'Round 1',
    String tournamentId = 'T_AUTO',
  }) {
    return LiveMatch(
      id: id,
      tournamentId: tournamentId,
      teamA: teamA,
      teamB: teamB,
      round: round,
      startTime: DateTime(2026, 10, 9, 8),
      status: LiveMatchStatus.upcoming,
      category: category,
      fixtureOrder: order,
    );
  }

  AutoScheduleConfig config({
    int start = 9 * 60,
    int end = 18 * 60,
    List<String> courts = const ['Court 1', 'Court 2'],
    int rest = 15,
    bool balance = true,
    bool breaks = false,
    List<AutoBreak> breakList = const [],
    List<String> order = const ['mensSingles', 'mensDoubles'],
    Map<String, int>? durations,
  }) {
    return AutoScheduleConfig(
      startDate: DateTime(2026, 10, 9),
      endDate: DateTime(2026, 10, 9),
      startMinutes: start,
      endMinutes: end,
      courts: courts,
      durationByCategory: durations ??
          const {
            'mensSingles': 40,
            'mensDoubles': 45,
            'womensDoubles': 45,
            'mixedDoubles': 45,
          },
      restMinutes: rest,
      balanceCourts: balance,
      breaksEnabled: breaks,
      breaks: breakList,
      categoryOrder: order,
    );
  }

  test('same player waits out the rest across singles and doubles', () {
    final plan = AutoScheduleEngine.schedule(
      config: config(),
      matches: [
        match(
          id: 'MS',
          category: LeaderboardCategory.mensSingles,
          teamA: 'Arjun Desai',
          teamB: 'Other Player',
          order: 0,
        ),
        match(
          id: 'MD',
          category: LeaderboardCategory.mensDoubles,
          teamA: 'Arjun Desai / Rohan Mehta',
          teamB: 'Karan Shah / Ishaan Kapoor',
          order: 0,
        ),
      ],
      umpires: const [],
    );
    final singles = plan.placementFor('MS')!;
    final doubles = plan.placementFor('MD')!;
    expect(plan.unscheduled, isEmpty);
    expect(
      doubles.start.difference(singles.end).inMinutes,
      greaterThanOrEqualTo(15),
    );
    expect(singles.court, isNot(doubles.court));
  });

  test('a doubles partner shares the singles rest rule', () {
    final plan = AutoScheduleEngine.schedule(
      config: config(courts: const ['Court 1']),
      matches: [
        match(
          id: 'MS',
          category: LeaderboardCategory.mensSingles,
          teamA: 'Rohan Mehta',
          teamB: 'Other Player',
          order: 0,
        ),
        match(
          id: 'MD',
          category: LeaderboardCategory.mensDoubles,
          teamA: 'Arjun Desai / Rohan Mehta',
          teamB: 'Karan Shah / Ishaan Kapoor',
          order: 1,
        ),
      ],
      umpires: const [],
    );
    expect(plan.unscheduled, isEmpty);
    final singles = plan.placementFor('MS')!;
    final doubles = plan.placementFor('MD')!;
    expect(
      doubles.start.difference(singles.end).inMinutes,
      greaterThanOrEqualTo(15),
    );
  });

  test('different players share a start time on separate courts', () {
    final plan = AutoScheduleEngine.schedule(
      config: config(),
      matches: [
        match(
          id: 'A',
          category: LeaderboardCategory.mensSingles,
          teamA: 'Player A',
          teamB: 'Player B',
          order: 0,
        ),
        match(
          id: 'B',
          category: LeaderboardCategory.mensSingles,
          teamA: 'Player C',
          teamB: 'Player D',
          order: 1,
        ),
      ],
      umpires: const [],
    );
    expect(plan.placementFor('A')!.start, plan.placementFor('B')!.start);
    expect(plan.placementFor('A')!.court, isNot(plan.placementFor('B')!.court));
  });

  test('a full court leaves the extra match unscheduled with a reason', () {
    final plan = AutoScheduleEngine.schedule(
      config: config(courts: const ['Court 1'], end: 10 * 60),
      matches: [
        match(
          id: 'A',
          category: LeaderboardCategory.mensSingles,
          teamA: 'Player A',
          teamB: 'Player B',
          order: 0,
        ),
        match(
          id: 'B',
          category: LeaderboardCategory.mensSingles,
          teamA: 'Player C',
          teamB: 'Player D',
          order: 1,
        ),
      ],
      umpires: const [],
    );
    expect(plan.placements, hasLength(1));
    expect(plan.unscheduled, hasLength(1));
    expect(plan.unscheduled.first.reason, isNotEmpty);
    expect(plan.unscheduled.first.suggestion, contains('court'));
  });

  test('matches do not run through a session break', () {
    final plan = AutoScheduleEngine.schedule(
      config: config(
        breaks: true,
        breakList: const [
          AutoBreak(
            id: 'lunch',
            name: 'Lunch Break',
            startMinutes: 9 * 60 + 30,
            endMinutes: 10 * 60,
          ),
        ],
      ),
      matches: [
        match(
          id: 'A',
          category: LeaderboardCategory.mensSingles,
          teamA: 'Player A',
          teamB: 'Player B',
          order: 0,
        ),
      ],
      umpires: const [],
    );
    final placed = plan.placementFor('A')!;
    expect(placed.start, DateTime(2026, 10, 9, 10));
    expect(placed.end.isAfter(DateTime(2026, 10, 9, 10)), isTrue);
  });

  test('one umpire is not placed on two matches at once', () {
    final plan = AutoScheduleEngine.schedule(
      config: config(),
      matches: [
        match(
          id: 'A',
          category: LeaderboardCategory.mensSingles,
          teamA: 'Player A',
          teamB: 'Player B',
          order: 0,
        ),
        match(
          id: 'B',
          category: LeaderboardCategory.womensDoubles,
          teamA: 'Player C / Player D',
          teamB: 'Player E / Player F',
          order: 0,
        ),
      ],
      umpires: [
        TournamentUmpire(id: 'u1', name: 'Sameer Kulkarni'),
      ],
    );
    final ids = [
      plan.placementFor('A')!.umpireId,
      plan.placementFor('B')!.umpireId,
    ].whereType<String>().toList();
    expect(ids.toSet().length, ids.length);
    expect(ids, contains('u1'));
  });

  test('moving a match onto a player clash is rejected', () {
    final plan = AutoScheduleEngine.schedule(
      config: config(),
      matches: [
        match(
          id: 'MS',
          category: LeaderboardCategory.mensSingles,
          teamA: 'Arjun Desai',
          teamB: 'Other Player',
          order: 0,
        ),
        match(
          id: 'MD',
          category: LeaderboardCategory.mensDoubles,
          teamA: 'Arjun Desai / Rohan Mehta',
          teamB: 'Karan Shah / Ishaan Kapoor',
          order: 0,
        ),
      ],
      umpires: const [],
    );
    final singles = plan.placementFor('MS')!;
    final moved = AutoScheduleEngine.moveMatch(
      plan: plan,
      config: config(),
      matches: [
        match(
          id: 'MS',
          category: LeaderboardCategory.mensSingles,
          teamA: 'Arjun Desai',
          teamB: 'Other Player',
          order: 0,
        ),
        match(
          id: 'MD',
          category: LeaderboardCategory.mensDoubles,
          teamA: 'Arjun Desai / Rohan Mehta',
          teamB: 'Karan Shah / Ishaan Kapoor',
          order: 0,
        ),
      ],
      umpires: const [],
      matchId: 'MD',
      court: singles.court == 'Court 1' ? 'Court 2' : 'Court 1',
      start: singles.start,
    );
    expect(moved.plan, isNull);
    expect(moved.error, contains('Arjun Desai'));
  });

  test('end time before start time is rejected', () {
    final problem = config(start: 18 * 60, end: 9 * 60).validate();
    expect(problem, contains('End time'));
  });

  testWidgets('configure, preview, and approve writes the official timetable',
      (tester) async {
    final state = AppState.instance;
    state.debugResetCourtScheduleState();
    const tid = 'T_AUTO_UI';
    const orgId = 'org_auto';
    state.currentUser = const AppUser(
      id: orgId,
      name: 'Organizer',
      email: 'org@sports1.test',
    );
    state.tournaments.removeWhere((t) => t.id == tid);
    state.matches.removeWhere((m) => m.tournamentId == tid);
    state.tournaments.add(
      Tournament(
        id: tid,
        name: 'Auto schedule test',
        sport: Sport.badminton,
        location: 'Hall',
        start: DateTime(2026, 10, 9),
        end: DateTime(2026, 10, 9),
        format: TournamentFormat.knockout,
        maxParticipants: 32,
        entryFee: 0,
        description: 'test',
        organizerId: orgId,
        organizerName: 'Organizer',
        status: TournamentStatus.upcoming,
        courtCount: 2,
        categories: const [
          LeaderboardCategory.mensSingles,
          LeaderboardCategory.mensDoubles,
        ],
      ),
    );
    state.matches.addAll([
      match(
        id: 'AUTO_MS',
        tournamentId: tid,
        category: LeaderboardCategory.mensSingles,
        teamA: 'Arjun Desai',
        teamB: 'Other Player',
        order: 0,
      ),
      match(
        id: 'AUTO_MD',
        tournamentId: tid,
        category: LeaderboardCategory.mensDoubles,
        teamA: 'Karan Shah / Ishaan Kapoor',
        teamB: 'Rohan Mehta / Neel Joshi',
        order: 0,
      ),
    ]);

    final tournament = state.tournaments.firstWhere((t) => t.id == tid);
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAutoScheduleDialog(context, tournament),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Auto Schedule'), findsOneWidget);
    expect(find.text('Tournament Schedule'), findsOneWidget);
    expect(find.text('Court Availability'), findsOneWidget);
    expect(find.text('What Happens Next?'), findsOneWidget);

    await tester.tap(find.byKey(const Key('auto-schedule-generate')));
    await tester.pumpAndSettle();
    expect(find.text('Proceed to Approve'), findsOneWidget);

    await tester.tap(find.text('Proceed to Approve'));
    await tester.pumpAndSettle();
    expect(find.text('Approve the timetable'), findsOneWidget);

    await tester.tap(find.byKey(const Key('auto-schedule-approve')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(state.matchById('AUTO_MS')!.court, isNotEmpty);
    expect(state.matchById('AUTO_MD')!.court, isNotEmpty);
    expect(state.matchById('AUTO_MS')!.scheduleFixed, isTrue);
    expect(state.matchById('AUTO_MS')!.startTime.hour, 9);

    state.matches.removeWhere((m) => m.tournamentId == tid);
    state.tournaments.removeWhere((t) => t.id == tid);
    state.currentUser = null;
    state.debugStopLocalPoll();
    await tester.binding.setSurfaceSize(null);
  });
}
