import '../models/tournament_models.dart';
import 'leaderboard.dart';
import 'tournament_scheduler.dart';

class FormatStandingRow {
  final String name;
  final String? groupId;
  int played;
  int won;
  int lost;
  int points;
  int gamesWon;
  int gamesLost;
  int rallyPointsFor;
  int rallyPointsAgainst;

  FormatStandingRow({
    required this.name,
    this.groupId,
    this.played = 0,
    this.won = 0,
    this.lost = 0,
    this.points = 0,
    this.gamesWon = 0,
    this.gamesLost = 0,
    this.rallyPointsFor = 0,
    this.rallyPointsAgainst = 0,
  });

  int get gamesDiff => gamesWon - gamesLost;
  int get rallyDiff => rallyPointsFor - rallyPointsAgainst;
}

/// Did [a] beat [b] in a finished head-to-head match?
bool? headToHeadWinner(
  String a,
  String b,
  Iterable<LiveMatch> matches,
  LeaderboardCategory category,
) {
  final aKey = a.trim().toLowerCase();
  final bKey = b.trim().toLowerCase();

  for (final m in matches) {
    if (m.category != category || m.status != LiveMatchStatus.finished) continue;
    final aWon = m.sideAWon;
    if (aWon == null) continue;

    final sideA = standingNamesOnSide(m.teamA, category)
        .map((n) => n.toLowerCase())
        .toSet();
    final sideB = standingNamesOnSide(m.teamB, category)
        .map((n) => n.toLowerCase())
        .toSet();

    final aOnA = sideA.contains(aKey);
    final aOnB = sideB.contains(aKey);
    final bOnA = sideA.contains(bKey);
    final bOnB = sideB.contains(bKey);

    if ((aOnA && bOnB) || (aOnB && bOnA)) {
      if (aOnA && bOnB) return aWon;
      if (aOnB && bOnA) return !aWon;
    }
  }
  return null;
}

int _compareRows(
  FormatStandingRow a,
  FormatStandingRow b,
  Iterable<LiveMatch> matches,
  LeaderboardCategory category,
) {
  final byPts = b.points.compareTo(a.points);
  if (byPts != 0) return byPts;

  final h2h = headToHeadWinner(a.name, b.name, matches, category);
  if (h2h == true) return -1;
  if (h2h == false) return 1;

  final byRally = b.rallyDiff.compareTo(a.rallyDiff);
  if (byRally != 0) return byRally;

  final byGames = b.gamesDiff.compareTo(a.gamesDiff);
  if (byGames != 0) return byGames;

  return a.name.compareTo(b.name);
}

/// League / round-robin table from finished matches in a category.
List<FormatStandingRow> computeFormatStandings({
  required Iterable<LiveMatch> matches,
  required LeaderboardCategory category,
  required TournamentFormat format,
  String? groupId,
  MatchStage? stage,
}) {
  if (format == TournamentFormat.knockout) return const [];

  final pool = matches.where((m) {
    if (m.category != category) return false;
    if (stage != null && m.stage != stage) return false;
    if (groupId != null && m.groupId != groupId) return false;
    return true;
  });

  final stats = <String, FormatStandingRow>{};

  FormatStandingRow rowFor(String name, {String? gid}) =>
      stats.putIfAbsent(name, () => FormatStandingRow(name: name, groupId: gid));

  for (final m in pool) {
    if (m.status != LiveMatchStatus.finished) continue;
    final aWon = m.sideAWon;
    if (aWon == null) continue;

    void recordSide(String side, bool wonMatch, bool isSideA) {
      final gW = isSideA ? m.gamesA : m.gamesB;
      final gL = isSideA ? m.gamesB : m.gamesA;
      var rFor = 0;
      var rAgainst = 0;
      for (final p in m.periods) {
        if (isSideA) {
          rFor += p.$1;
          rAgainst += p.$2;
        } else {
          rFor += p.$2;
          rAgainst += p.$1;
        }
      }
      for (final name in standingNamesOnSide(side, category)) {
        final row = rowFor(name, gid: m.groupId);
        row.played++;
        if (wonMatch) {
          row.won++;
          row.points += format == TournamentFormat.league ? 3 : 1;
        } else {
          row.lost++;
        }
        row.gamesWon += gW;
        row.gamesLost += gL;
        row.rallyPointsFor += rFor;
        row.rallyPointsAgainst += rAgainst;
      }
    }

    recordSide(m.teamA, aWon, true);
    recordSide(m.teamB, !aWon, false);
  }

  final finishedMatches = pool.where((m) => m.status == LiveMatchStatus.finished);
  final rows = stats.values.toList()
    ..sort((a, b) => _compareRows(a, b, finishedMatches, category));

  return rows;
}

/// Standings split by group id.
Map<String, List<FormatStandingRow>> computeGroupStandings({
  required Iterable<LiveMatch> matches,
  required LeaderboardCategory category,
  required TournamentFormat format,
}) {
  final groupIds = matches
      .where((m) => m.category == category && m.stage == MatchStage.group)
      .map((m) => m.groupId)
      .whereType<String>()
      .toSet()
      .toList()
    ..sort();

  if (groupIds.isEmpty) {
    return {
      'All': computeFormatStandings(
        matches: matches,
        category: category,
        format: format,
        stage: MatchStage.group,
      ),
    };
  }

  return {
    for (final gid in groupIds)
      gid: computeFormatStandings(
        matches: matches,
        category: category,
        format: format,
        groupId: gid,
        stage: MatchStage.group,
      ),
  };
}

/// Top advancers for knockout seeding (single pool or per-group).
///
/// Multi-group: top [advanceCount] from each group, interleaved (A1, B1, …).
/// Single pool: top half of the table, rounded down to a power of 2 (so a
/// 16-player pool → top 8 → quarters; 8-player → top 4 → semis), at least
/// [advanceCount] when the pool is large enough.
List<String> pickKnockoutAdvancers({
  required Map<String, List<FormatStandingRow>> groupStandings,
  required int advanceCount,
}) {
  if (groupStandings.length == 1 && groupStandings.containsKey('All')) {
    final rows = groupStandings['All']!;
    final n = knockoutFieldFromPool(rows.length, advanceCount);
    return rows.take(n).map((r) => r.name).toList();
  }
  return interleaveAdvancers(
    pickAdvancersByGroup(
      groupStandings: groupStandings,
      advanceCount: advanceCount,
    ),
  );
}

/// Power-of-two knockout field size from a single round-robin pool.
int knockoutFieldFromPool(int poolSize, int advanceHint) {
  if (poolSize < 2) return poolSize;
  // Top half, snapped down to a power of 2 (16 → 8, 12 → 4, 8 → 4, 5 → 2).
  final half = poolSize ~/ 2;
  var size = 1;
  while (size * 2 <= half) {
    size *= 2;
  }
  if (size < 2) size = 2;
  // Honour advanceHint when the organizer asked for more than top-half.
  if (advanceHint > size && advanceHint <= poolSize) {
    var bumped = 1;
    while (bumped < advanceHint) {
      bumped *= 2;
    }
    size = bumped <= poolSize ? bumped : advanceHint.clamp(2, poolSize);
  }
  return size.clamp(2, poolSize);
}

/// Top [advanceCount] from each group for knockout seeding.
Map<String, List<String>> pickAdvancersByGroup({
  required Map<String, List<FormatStandingRow>> groupStandings,
  required int advanceCount,
}) {
  final out = <String, List<String>>{};
  for (final entry in groupStandings.entries) {
    if (entry.key == 'All') continue;
    out[entry.key] = entry.value
        .take(advanceCount)
        .map((r) => r.name)
        .toList();
  }
  return out;
}

/// Knockout rounds grouped for bracket display.
Map<String, List<LiveMatch>> groupKnockoutByRound(List<LiveMatch> matches) {
  final map = <String, List<LiveMatch>>{};
  for (final m in matches) {
    map.putIfAbsent(m.round, () => []).add(m);
  }
  for (final list in map.values) {
    list.sort((a, b) => a.fixtureOrder.compareTo(b.fixtureOrder));
  }
  return map;
}

/// Fixtures grouped by round label.
Map<String, List<LiveMatch>> groupMatchesByRound(List<LiveMatch> matches) {
  final map = <String, List<LiveMatch>>{};
  for (final m in matches) {
    if (m.teamA == 'BYE' || m.teamB == 'BYE') continue;
    map.putIfAbsent(m.round, () => []).add(m);
  }
  for (final list in map.values) {
    list.sort((a, b) => a.fixtureOrder.compareTo(b.fixtureOrder));
  }

  final keys = map.keys.toList()
    ..sort((a, b) {
      final ma = map[a]!.first.fixtureOrder;
      final mb = map[b]!.first.fixtureOrder;
      return ma.compareTo(mb);
    });

  return {for (final k in keys) k: map[k]!};
}

/// Group-stage fixtures by pool.
Map<String, List<LiveMatch>> groupMatchesByPool(List<LiveMatch> matches) {
  final map = <String, List<LiveMatch>>{};
  for (final m in matches) {
    if (m.teamA == 'BYE' || m.teamB == 'BYE') continue;
    final key = m.groupId ?? 'All';
    map.putIfAbsent(key, () => []).add(m);
  }
  for (final list in map.values) {
    list.sort((a, b) => a.fixtureOrder.compareTo(b.fixtureOrder));
  }
  final keys = map.keys.toList()..sort();
  return {for (final k in keys) k: map[k]!};
}

int gamesDiff(FormatStandingRow row) => row.gamesDiff;

int rallyDiff(FormatStandingRow row) => row.rallyDiff;

bool groupStageComplete(List<LiveMatch> groupMatches) {
  if (groupMatches.isEmpty) return false;
  return groupMatches.every((m) => m.status == LiveMatchStatus.finished);
}
