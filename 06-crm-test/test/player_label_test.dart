import 'package:flutter_test/flutter_test.dart';

import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/utils/player_label.dart';

void main() {
  test('format shortens middle name to initial', () {
    expect(PlayerLabel.format('Yash Dubal', '0421'), 'Yash Dubal');
    expect(PlayerLabel.format('Yash Uttam Dubal'), 'Yash U Dubal');
    expect(PlayerLabel.bareName('Yash Dubal - 0421'), 'Yash Dubal');
    expect(PlayerLabel.codeOf('Yash Dubal - 0421'), '0421');
    expect(PlayerLabel.matches('Yash Dubal - 0421', 'Yash Dubal'), isTrue);
    expect(PlayerLabel.matches('Yash Dubal - 0421', 'Yash Dubal - 0421'), isTrue);
    expect(PlayerLabel.matches('Yash Dubal - 0421', 'Yash Dubal - 9999'), isFalse);
    expect(PlayerLabel.matches('Yash Uttam Dubal', 'Yash U Dubal'), isTrue);
  });

  test('fullName and first/middle/last helpers', () {
    expect(PlayerLabel.fullName('Yash', 'Dubal'), 'Yash Dubal');
    expect(PlayerLabel.fullName('Yash', 'Dubal', 'Uttam'), 'Yash Uttam Dubal');
    expect(PlayerLabel.hasFirstAndLast('Yash Dubal'), isTrue);
    expect(PlayerLabel.hasFirstAndLast('Yash'), isFalse);
    expect(PlayerLabel.splitName('Suraj Patel'), ('Suraj', '', 'Patel'));
    expect(
      PlayerLabel.splitName('Yash Uttam Dubal'),
      ('Yash', 'Uttam', 'Dubal'),
    );
    expect(PlayerLabel.bareSide('Yash Dubal - 1111 / Suraj Patel - 2222'),
        'Yash Dubal / Suraj Patel');
  });

  test('registration displayName uses First M Last', () {
    final singles = Registration(
      tournamentId: 'T1',
      userId: 'u1',
      playerName: 'Yash Uttam Dubal',
      playerCode: '1111',
      registeredAt: DateTime(2026),
    );
    expect(singles.displayName, 'Yash U Dubal');

    final doubles = Registration(
      tournamentId: 'T1',
      userId: 'u2',
      playerName: 'Yash Uttam Dubal',
      playerCode: '2222',
      registeredAt: DateTime(2026),
      category: LeaderboardCategory.mensDoubles,
      partnerName: 'Suraj Kumar Patel',
      partnerCode: '3333',
    );
    expect(doubles.displayName, 'Yash U Dubal / Suraj K Patel');
  });

  test('sideContainsPlayer matches bare name or legacy labeled name', () {
    expect(
      LiveMatch.sideContainsPlayer('Yash Dubal - 1111', 'Yash Dubal'),
      isTrue,
    );
    expect(
      LiveMatch.sideContainsPlayer(
        'Yash Dubal - 1111 / Suraj Patel - 2222',
        'Suraj Patel - 2222',
      ),
      isTrue,
    );
    expect(
      LiveMatch.displayNamesOnSide('Yash Dubal - 1111'),
      ['Yash Dubal'],
    );
  });
}
