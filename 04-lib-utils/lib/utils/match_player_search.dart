import '../models/tournament_models.dart';

/// True when [query] is empty or appears in either side of [match].
bool matchFeaturesPlayer(LiveMatch match, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  bool hit(String s) => s.toLowerCase().contains(q);
  if (hit(match.teamA) || hit(match.teamB)) return true;
  for (final name in [...match.sideAPlayers, ...match.sideBPlayers]) {
    if (hit(name)) return true;
  }
  return false;
}

List<LiveMatch> matchesForPlayerQuery(
  Iterable<LiveMatch> matches,
  String query,
) =>
    matches.where((m) => matchFeaturesPlayer(m, query)).toList();
