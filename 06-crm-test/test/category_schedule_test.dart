import 'package:flutter_test/flutter_test.dart';

import 'package:sportsone/models/tournament_models.dart';
import 'package:sportsone/theme/app_theme.dart';

void main() {
  test('Fmt.scheduleWhen includes weekday and 12-hour time', () {
    final when = DateTime(2026, 8, 29, 9, 30);
    expect(Fmt.weekdayDate(when), 'Sat, 29 Aug 2026');
    expect(Fmt.time12(when), '9:30 am');
    expect(Fmt.scheduleWhen(when), 'Sat, 29 Aug 2026 · 9:30 am');
    expect(Fmt.time12(DateTime(2026, 8, 29, 0, 5)), '12:05 am');
    expect(Fmt.time12(DateTime(2026, 8, 29, 12, 0)), '12:00 pm');
  });

  test('category schedule round-trips through json', () {
    final row = CategoryScheduleEntry(
      category: LeaderboardCategory.mensDoubles,
      startsAt: DateTime(2026, 8, 30, 14, 0),
      note: 'Report 1:30 pm',
    );
    final copy = CategoryScheduleEntry.fromJson(row.toJson());
    expect(copy.category, LeaderboardCategory.mensDoubles);
    expect(copy.startsAt, DateTime(2026, 8, 30, 14, 0));
    expect(copy.note, 'Report 1:30 pm');
  });
}
