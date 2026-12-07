import '../models/tournament_models.dart';

/// BWF-style score call for the umpire to read aloud (server score first).
String bwfScoreAnnouncement(LiveMatch match, {required bool serverSideA}) {
  final a = match.scoreA;
  final b = match.scoreB;

  String word(int n) => n == 0 ? 'Love' : '$n';

  if (a == b) {
    if (a == 0) return 'Love all';
    return '$a all';
  }

  if (serverSideA) {
    return '${word(a)} – ${word(b)}';
  }
  return '${word(b)} – ${word(a)}';
}

/// Infer which side is serving from rally history (BWF: serve stays on win, passes on loss).
/// Prefer [LiveMatch.serverSideA] when the match is live and tracked.
bool inferServingSideA(LiveMatch match, List<bool> pointsToA) {
  if (match.status == LiveMatchStatus.live ||
      match.status == LiveMatchStatus.finished) {
    // Prefer persisted state when it has been initialized via startMatch.
    if (match.playedStartedAt != null) return match.serverSideA;
  }
  var serverA = match.serverSideAInitial;
  for (final toA in pointsToA) {
    final serverWon = (serverA && toA) || (!serverA && !toA);
    if (!serverWon) serverA = !serverA;
  }
  return serverA;
}

/// Games won strip, e.g. "1 – 0".
String bwfGamesLine(LiveMatch match) {
  if (match.periods.isEmpty &&
      match.gamesA == 0 &&
      match.gamesB == 0 &&
      match.status == LiveMatchStatus.upcoming) {
    return '–';
  }
  return '${match.gamesA} – ${match.gamesB}';
}
