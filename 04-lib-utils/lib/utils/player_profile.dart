import '../models/tournament_models.dart';
import '../state/app_state.dart';
import 'leaderboard.dart';

String playerStatsPath(String playerKey) =>
    '/stats/${Uri.encodeComponent(playerKey)}';

/// One finished match, told from the profile owner's side of the net.
class PlayerResult {
  final LiveMatch match;
  final String tournamentName;
  final bool won;
  final String opponent;

  /// Opponent's identity key; null for doubles pairs.
  final String? opponentKey;
  final List<({String key, String name})> partners;

  /// Game scores with the owner's points first, e.g. `21-16, 21-18`.
  final String score;

  const PlayerResult({
    required this.match,
    required this.tournamentName,
    required this.won,
    required this.opponent,
    required this.opponentKey,
    required this.partners,
    required this.score,
  });

  String get roundShort => shortRound(match.round);
  bool get isFinal => match.round.trim().toLowerCase() == 'final';
}

class PlayerTournamentRow {
  final String tournamentId;
  final String name;
  final DateTime date;
  final int wins;
  final int losses;
  final bool champion;

  const PlayerTournamentRow({
    required this.tournamentId,
    required this.name,
    required this.date,
    required this.wins,
    required this.losses,
    required this.champion,
  });
}

class PartnerRow {
  final String key;
  final String name;
  final int matches;
  final int wins;

  const PartnerRow({
    required this.key,
    required this.name,
    required this.matches,
    required this.wins,
  });
}

class PlayerProfileData {
  final String key;
  final String name;
  final int? rank;
  final int points;
  final String subtitle;
  final List<PlayerResult> results;
  final List<PlayerTournamentRow> tournaments;
  final List<PartnerRow> partners;

  const PlayerProfileData({
    required this.key,
    required this.name,
    required this.rank,
    required this.points,
    required this.subtitle,
    required this.results,
    required this.tournaments,
    required this.partners,
  });

  int get matches => results.length;
  int get wins => results.where((r) => r.won).length;
  int get winPercent => matches == 0 ? 0 : (wins * 100 / matches).round();
  int get titles => tournaments.where((t) => t.champion).length;
}

String shortRound(String round) {
  final r = round.trim();
  switch (r.toLowerCase()) {
    case 'final':
      return 'F';
    case 'semi final':
    case 'semi-final':
      return 'SF';
    case 'quarter final':
    case 'quarter-final':
      return 'QF';
  }
  final roundOf =
      RegExp(r'^round of (\d+)$', caseSensitive: false).firstMatch(r);
  if (roundOf != null) return 'R${roundOf.group(1)}';
  return r.replaceAllMapped(
    RegExp(r'\bRound (\d+)'),
    (m) => 'R${m.group(1)}',
  );
}

/// Name of the category without the "Open" prefix ("Men's Singles").
String categoryDisplay(LeaderboardCategory c) =>
    c.band.family == CategoryFamily.open ? c.kind.label : c.label;

String _cityFrom(String location) {
  final parts = location
      .split(',')
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isNotEmpty && parts.last.toLowerCase() == 'india') {
    parts.removeLast();
  }
  if (parts.isEmpty) return '';
  if (parts.length == 1) return parts.first;
  return parts[parts.length - 2];
}

/// Builds the stats page for [playerKey] from finished matches. Returns null
/// when the player has never appeared on a match sheet or entry list.
PlayerProfileData? buildPlayerProfile(AppState state, String playerKey) {
  final identity = state.playerIdentity();
  final names = state.tournamentNameById;
  final results = <PlayerResult>[];
  final nameCounts = <String, int>{};
  final catCounts = <LeaderboardCategory, int>{};

  for (final m in state.matches) {
    if (m.status != LiveMatchStatus.finished) continue;
    final aWon = m.sideAWon;
    if (aWon == null) continue;
    final sideA = playersOnSide(m.teamA, m.category);
    final sideB = playersOnSide(m.teamB, m.category);
    final mineA = sideA.where((n) => identity(m, n) == playerKey).toList();
    final mineB = sideB.where((n) => identity(m, n) == playerKey).toList();
    if (mineA.isEmpty && mineB.isEmpty) continue;

    final onA = mineA.isNotEmpty;
    final me = onA ? mineA.first : mineB.first;
    nameCounts[me] = (nameCounts[me] ?? 0) + 1;
    catCounts[m.category] = (catCounts[m.category] ?? 0) + 1;

    final mySide = onA ? sideA : sideB;
    final theirSide = onA ? sideB : sideA;
    final opponentLabel = normalizeTeamName(onA ? m.teamB : m.teamA);
    final score = m.periods
        .map((p) => onA ? '${p.$1}-${p.$2}' : '${p.$2}-${p.$1}')
        .join(', ');

    results.add(PlayerResult(
      match: m,
      tournamentName: m.isFriendly
          ? 'Friendly match'
          : (names[m.tournamentId] ?? 'Tournament'),
      won: onA ? aWon : !aWon,
      opponent: opponentLabel,
      opponentKey: theirSide.length == 1 ? identity(m, theirSide.first) : null,
      partners: [
        for (final n in mySide)
          if (identity(m, n) != playerKey) (key: identity(m, n), name: n),
      ],
      score: score,
    ));
  }

  results.sort((a, b) => b.match.startTime.compareTo(a.match.startTime));

  var name = '';
  if (nameCounts.isNotEmpty) {
    name = (nameCounts.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value)))
        .first
        .key;
  }
  if (name.isEmpty) {
    for (final r in state.registrations) {
      if (state.playerKeyFor(r.tournamentId, r.category, r.playerName) ==
          playerKey) {
        name = r.playerName;
        catCounts[r.category] = (catCounts[r.category] ?? 0) + 1;
        break;
      }
    }
  }
  if (name.isEmpty) return null;

  final overall = state.overallLeaderboard();
  final rankIndex = overall.indexWhere((row) => row.playerKey == playerKey);

  final byTournament = <String, List<PlayerResult>>{};
  for (final r in results) {
    if (r.match.isFriendly) continue;
    byTournament.putIfAbsent(r.match.tournamentId, () => []).add(r);
  }
  final tournaments = [
    for (final entry in byTournament.entries)
      PlayerTournamentRow(
        tournamentId: entry.key,
        name: names[entry.key] ?? 'Tournament',
        date: state.tournamentById(entry.key)?.start ??
            entry.value.first.match.startTime,
        wins: entry.value.where((r) => r.won).length,
        losses: entry.value.where((r) => !r.won).length,
        champion: entry.value.any((r) => r.won && r.isFinal),
      ),
  ]..sort((a, b) => b.date.compareTo(a.date));

  final partnerStats = <String, ({String name, int matches, int wins})>{};
  for (final r in results) {
    for (final p in r.partners) {
      final prev = partnerStats[p.key];
      partnerStats[p.key] = (
        name: prev?.name ?? p.name,
        matches: (prev?.matches ?? 0) + 1,
        wins: (prev?.wins ?? 0) + (r.won ? 1 : 0),
      );
    }
  }
  final partners = [
    for (final e in partnerStats.entries)
      PartnerRow(
        key: e.key,
        name: e.value.name,
        matches: e.value.matches,
        wins: e.value.wins,
      ),
  ]..sort((a, b) => b.matches.compareTo(a.matches));

  final topCategory = catCounts.isEmpty
      ? null
      : (catCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
          .first
          .key;
  final latestTournament = results
      .where((r) => !r.match.isFriendly)
      .map((r) => state.tournamentById(r.match.tournamentId))
      .whereType<Tournament>()
      .firstOrNull;
  final city =
      latestTournament == null ? '' : _cityFrom(latestTournament.location);
  final subtitle = [
    if (topCategory != null) categoryDisplay(topCategory),
    if (city.isNotEmpty) city,
  ].join('  ·  ');

  return PlayerProfileData(
    key: playerKey,
    name: name,
    rank: rankIndex < 0 ? null : rankIndex + 1,
    points: rankIndex < 0 ? 0 : overall[rankIndex].totalPoints,
    subtitle: subtitle,
    results: results,
    tournaments: tournaments,
    partners: partners,
  );
}
