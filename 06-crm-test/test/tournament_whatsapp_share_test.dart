import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/utils/tournament_whatsapp_share.dart';

void main() {
  test('finished tournament share names the event, dates, venue and categories', () {
    final tournament = Tournament(
      id: 'goa-open',
      name: 'Kompte Panjim',
      sport: Sport.badminton,
      location: 'Panjim, North Goa',
      start: DateTime(2026, 12, 5),
      end: DateTime(2026, 12, 6),
      format: TournamentFormat.knockout,
      maxParticipants: 64,
      entryFee: 700,
      description: 'City open',
      organizerId: 'host',
      organizerName: 'Kompte',
      status: TournamentStatus.completed,
      registrationCloses: DateTime(2026, 12, 3),
      categories: const [
        LeaderboardCategory.mensSingles,
        LeaderboardCategory.u15BoysSingles,
      ],
    );

    final text = completedTournamentShareText(tournament);

    expect(text, startsWith('https://sports1.co.in/share/t/goa-open'));
    expect(text, contains('*KOMPTE PANJIM*'));
    expect(text, contains('5th–6th December 2026'));
    expect(text, contains('3rd December 2026'));
    expect(text, contains('Panjim, North Goa'));
    expect(text, contains("Open Men's Singles"));
    expect(text, contains('Under 15 Boys Singles'));
    expect(text, contains('This tournament is complete'));
    expect(text, contains('https://sports1.co.in/tournament/goa-open'));
  });
}
