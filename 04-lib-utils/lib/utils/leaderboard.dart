import '../models/tournament_models.dart';

/// Maps a player name on a match sheet to a stable identity key.
///
/// `uid:<firebase uid>` for players who registered with their Google account,
/// `email:<email>` for doubles partners known only by email, and
/// `name:<lowercased name>` for organizer-typed entrants with no account.
typedef PlayerIdentity = String Function(LiveMatch match, String name);

String nameIdentity(LiveMatch _, String name) => 'name:${name.trim().toLowerCase()}';

class LeaderboardRow {
  final String playerKey;
  final String playerName;
  final int matchesPlayed;
  final int points;

  const LeaderboardRow({
    required this.playerKey,
    required this.playerName,
    required this.matchesPlayed,
    required this.points,
  });

  int get wins => points;
  int get losses => matchesPlayed - points;
}

class CategoryLeaderboardSlice {
  final LeaderboardCategory category;
  final int matchesPlayed;
  final int points;

  const CategoryLeaderboardSlice({
    required this.category,
    required this.matchesPlayed,
    required this.points,
  });
}

class OverallLeaderboardRow {
  final String playerKey;
  final String playerName;
  final int totalPoints;
  final int totalMatches;
  final List<CategoryLeaderboardSlice> categories;

  const OverallLeaderboardRow({
    required this.playerKey,
    required this.playerName,
    required this.totalPoints,
    required this.totalMatches,
    required this.categories,
  });

  int get wins => totalPoints;
  int get losses => totalMatches - totalPoints;
}

class PlayerMatchRecord {
  final String tournamentId;
  final String tournamentName;
  final LeaderboardCategory category;
  final String opponent;
  final bool won;
  final String scoreLabel;
  final DateTime playedAt;
  final String round;

  const PlayerMatchRecord({
    required this.tournamentId,
    required this.tournamentName,
    required this.category,
    required this.opponent,
    required this.won,
    required this.scoreLabel,
    required this.playedAt,
    required this.round,
  });
}

String _playerKey(String name) => name.trim().toLowerCase();

/// Normalize doubles pairing to a stable team label (e.g. `Bev / Yash`).
String normalizeTeamName(String side) {
  final trimmed = side.trim();
  if (trimmed.isEmpty) return trimmed;
  final parts = trimmed
      .split(RegExp(r'\s*/\s*|\s*&\s*|\s+\+\s+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (parts.length <= 1) return trimmed;
  return parts.join(' / ');
}

/// Split a side label into individual player names (doubles: `A / B`).
List<String> playersOnSide(String side, LeaderboardCategory category) {
  final trimmed = side.trim();
  if (trimmed.isEmpty) return const [];

  if (category.isDoubles) {
    return trimmed
        .split(RegExp(r'\s*/\s*|\s*&\s*|\s+\+\s+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }
  return [trimmed];
}

/// Names used on standings / category leaderboards.
/// Doubles keep one row per team (e.g. `Bev / Yash`), not per player.
List<String> standingNamesOnSide(String side, LeaderboardCategory category) {
  final trimmed = side.trim();
  if (trimmed.isEmpty) return const [];
  if (category.isDoubles) return [normalizeTeamName(trimmed)];
  return [trimmed];
}

List<LeaderboardRow> computeLeaderboard({
  required Iterable<LiveMatch> matches,
  required LeaderboardCategory category,
  PlayerIdentity identity = nameIdentity,
}) {
  final stats = <String, ({int played, int points})>{};
  final displayNames = <String, String>{};

  // Doubles rank the pair, keyed by both players' identities.
  void record(LiveMatch m, String side, {required bool won}) {
    final label = standingNamesOnSide(side, category).firstOrNull;
    if (label == null || label.isEmpty) return;
    final members = playersOnSide(side, category)
        .map((n) => identity(m, n))
        .toList()
      ..sort();
    final key = members.join('+');
    displayNames.putIfAbsent(key, () => label);
    final prev = stats[key];
    stats[key] = (
      played: (prev?.played ?? 0) + 1,
      points: (prev?.points ?? 0) + (won ? 1 : 0),
    );
  }

  for (final m in matches) {
    if (m.category != category) continue;
    if (m.status != LiveMatchStatus.finished) continue;

    final aWon = m.sideAWon;
    if (aWon == null) continue;

    record(m, m.teamA, won: aWon);
    record(m, m.teamB, won: !aWon);
  }

  final rows = stats.entries
      .map(
        (e) => LeaderboardRow(
          playerKey: e.key,
          playerName: displayNames[e.key] ?? e.key,
          matchesPlayed: e.value.played,
          points: e.value.points,
        ),
      )
      .toList()
    ..sort((a, b) {
      final byPts = b.points.compareTo(a.points);
      if (byPts != 0) return byPts;
      final byPlayed = b.matchesPlayed.compareTo(a.matchesPlayed);
      if (byPlayed != 0) return byPlayed;
      return a.playerName.compareTo(b.playerName);
    });

  return rows;
}

bool playerOnSide(String side, LeaderboardCategory category, String playerName) {
  final key = _playerKey(playerName);
  return playersOnSide(side, category)
      .any((name) => _playerKey(name) == key);
}

bool _identityOnSide(
  LiveMatch m,
  String side,
  String playerKey,
  PlayerIdentity identity,
) =>
    playersOnSide(side, m.category).any((n) => identity(m, n) == playerKey);

String _matchScoreLabel(LiveMatch m) {
  if (m.periods.isEmpty) return '—';
  final games = m.periods.map((p) => '${p.$1}-${p.$2}').join(', ');
  return games;
}

/// Combined standings across MS / MD / WS / WD (+1 per win in each).
List<OverallLeaderboardRow> computeOverallLeaderboard({
  required Iterable<LiveMatch> matches,
  PlayerIdentity identity = nameIdentity,
}) {
  final stats = <String, Map<LeaderboardCategory, ({int played, int points})>>{};
  final displayNames = <String, String>{};

  void record(LiveMatch m, String name, LeaderboardCategory category,
      {required bool won}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final key = identity(m, trimmed);
    displayNames.putIfAbsent(key, () => trimmed);
    final catStats = stats.putIfAbsent(key, () => {});
    final prev = catStats[category];
    catStats[category] = (
      played: (prev?.played ?? 0) + 1,
      points: (prev?.points ?? 0) + (won ? 1 : 0),
    );
  }

  for (final m in matches) {
    if (m.status != LiveMatchStatus.finished) continue;
    final aWon = m.sideAWon;
    if (aWon == null) continue;

    for (final name in playersOnSide(m.teamA, m.category)) {
      record(m, name, m.category, won: aWon);
    }
    for (final name in playersOnSide(m.teamB, m.category)) {
      record(m, name, m.category, won: !aWon);
    }
  }

  final rows = stats.entries.map((entry) {
    var totalPoints = 0;
    var totalMatches = 0;
    final slices = <CategoryLeaderboardSlice>[];

    for (final cat in LeaderboardCategory.values) {
      final s = entry.value[cat];
      if (s == null || s.played == 0) continue;
      totalPoints += s.points;
      totalMatches += s.played;
      slices.add(CategoryLeaderboardSlice(
        category: cat,
        matchesPlayed: s.played,
        points: s.points,
      ));
    }

    slices.sort((a, b) => b.points.compareTo(a.points));

    return OverallLeaderboardRow(
      playerKey: entry.key,
      playerName: displayNames[entry.key] ?? entry.key,
      totalPoints: totalPoints,
      totalMatches: totalMatches,
      categories: slices,
    );
  }).toList()
    ..sort((a, b) {
      final byPts = b.totalPoints.compareTo(a.totalPoints);
      if (byPts != 0) return byPts;
      final byPlayed = b.totalMatches.compareTo(a.totalMatches);
      if (byPlayed != 0) return byPlayed;
      return a.playerName.compareTo(b.playerName);
    });

  return rows;
}

/// Finished matches for one player, newest first.
List<PlayerMatchRecord> computePlayerMatchHistory({
  required Iterable<LiveMatch> matches,
  required String playerKey,
  required Map<String, String> tournamentNames,
  PlayerIdentity identity = nameIdentity,
}) {
  final records = <PlayerMatchRecord>[];

  for (final m in matches) {
    if (m.status != LiveMatchStatus.finished) continue;
    final aWon = m.sideAWon;
    if (aWon == null) continue;

    final onA = _identityOnSide(m, m.teamA, playerKey, identity);
    final onB = _identityOnSide(m, m.teamB, playerKey, identity);
    if (!onA && !onB) continue;

    final won = onA ? aWon : !aWon;
    final opponent = onA ? m.teamB : m.teamA;

    records.add(PlayerMatchRecord(
      tournamentId: m.tournamentId,
      tournamentName: tournamentNames[m.tournamentId] ?? 'Tournament',
      category: m.category,
      opponent: opponent,
      won: won,
      scoreLabel: _matchScoreLabel(m),
      playedAt: m.startTime,
      round: m.round,
    ));
  }

  records.sort((a, b) => b.playedAt.compareTo(a.playedAt));
  return records;
}
