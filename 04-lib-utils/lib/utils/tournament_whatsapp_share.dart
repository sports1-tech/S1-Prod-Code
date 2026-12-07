import '../models/tournament_models.dart';
import 'open_url.dart';

/// Public page WhatsApp reads for the flyer preview.
const _shareOrigin = 'https://sports1.co.in';

String completedTournamentShareUrl(String id) =>
    '$_shareOrigin/share/t/${Uri.encodeComponent(id.trim())}';

/// The sports1 page that Share link copies.
String tournamentPageUrl(String id) =>
    '$_shareOrigin/tournament/${Uri.encodeComponent(id.trim())}';

/// WhatsApp message: flyer link, then the tournament written out.
String completedTournamentShareText(Tournament tournament) {
  final name = tournament.name.trim();
  final sport = tournament.sport.label;
  final when = _range(tournament.start, tournament.end);
  final place = tournament.location.trim();
  final deadline = tournament.registrationCloses;
  final categories = _categories(tournament);
  final preview = completedTournamentShareUrl(tournament.id);
  final page = tournamentPageUrl(tournament.id);
  final lines = <String>[
    preview,
    '',
    '${_mark(tournament.sport)} *${name.toUpperCase()}*',
    '',
    if (when.isNotEmpty) '📅 *DATE:* $when',
    if (deadline != null)
      '🗓️ *Registration deadline:* ${_day(deadline)}',
    '',
    '📍 *VENUE*',
    place.isEmpty ? 'Venue will be announced soon' : place,
    if (tournament.entryFee > 0) ...[
      '',
      '💳 *ENTRY:* from ₹${tournament.entryFee}',
    ],
    if (categories.isNotEmpty) ...[
      '',
      '🏆 *CATEGORIES*',
      categories,
    ],
    '',
    switch (tournament.status) {
      TournamentStatus.completed =>
        'This tournament is complete. Draws, scores and the final results are on sports1.',
      TournamentStatus.live =>
        'The tournament is live. Follow the scores on sports1.',
      _ =>
        'Registration and the full details are on sports1.',
    },
    if (sport.isNotEmpty) 'Sport: $sport.',
    '',
    '*sports1*',
    page,
  ];
  return lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

void shareCompletedTournament(Tournament tournament) {
  final text = Uri.encodeComponent(completedTournamentShareText(tournament));
  openUrl('https://wa.me/?text=$text');
}

String _categories(Tournament tournament) {
  if (tournament.isCricket) {
    final names = tournament.cricket?.categories ?? const <CricketCategory>[];
    if (names.isNotEmpty) return names.map((c) => c.label).join('\n');
  }
  return tournament.categories.map((c) => c.label).join('\n');
}

String _mark(Sport sport) => switch (sport) {
      Sport.badminton => '🏸',
      Sport.cricket => '🏏',
      Sport.football => '⚽',
      Sport.tableTennis => '🏓',
      _ => '🏆',
    };

String _range(DateTime start, DateTime end) {
  final sameDay = start.year == end.year &&
      start.month == end.month &&
      start.day == end.day;
  if (sameDay) return _day(start);
  if (start.year == end.year && start.month == end.month) {
    return '${_ordinal(start.day)}–${_ordinal(end.day)} ${_month(start.month)} ${start.year}';
  }
  if (start.year == end.year) {
    return '${_ordinal(start.day)} ${_month(start.month)} – ${_ordinal(end.day)} ${_month(end.month)} ${start.year}';
  }
  return '${_day(start)} – ${_day(end)}';
}

String _day(DateTime date) =>
    '${_ordinal(date.day)} ${_month(date.month)} ${date.year}';

String _month(int month) => const [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ][month - 1];

String _ordinal(int day) {
  final teen = day % 100;
  if (teen >= 11 && teen <= 13) return '${day}th';
  return switch (day % 10) {
    1 => '${day}st',
    2 => '${day}nd',
    3 => '${day}rd',
    _ => '${day}th',
  };
}
