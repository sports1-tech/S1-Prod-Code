import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/utils/tournament_rules_text.dart';

void main() {
  test('strips legacy toggle lines and keeps organiser text', () {
    const raw = '''
Reporting time 8:00 AM
Waitlist opens when a category is full
Organizer approves each registration
Sponsorship details included
Prizes and rewards for winners
T-shirt / goodies for participants
Live scoring on the app
Organizer contact is published
Day-wise schedule will be added
Players must check in 30 minutes early.
No abusive language on court.
''';
    expect(
      organiserRulesText(raw),
      'Players must check in 30 minutes early.\nNo abusive language on court.',
    );
    expect(organiserRuleLines(raw), [
      'Players must check in 30 minutes early.',
      'No abusive language on court.',
    ]);
  });

  test('empty when only auto lines', () {
    expect(
      organiserRulesText(
        'Live scoring on the app\nPrizes and rewards for winners',
      ),
      '',
    );
    expect(organiserRuleLines('Live scoring on the app'), isEmpty);
  });
}
