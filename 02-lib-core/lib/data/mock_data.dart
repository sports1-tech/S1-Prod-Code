import '../models/models.dart';

/// In-memory mock database for the legacy player-directory screens.
///
/// Kept empty so the public Players / Search pages stay clean until real
/// player profiles are wired to sports1 tournament data.
class MockDb {
  MockDb._();

  static final List<Player> players = <Player>[];

  static Player? playerById(String id) {
    for (final p in players) {
      if (p.id.toLowerCase() == id.toLowerCase()) return p;
    }
    return null;
  }

  static List<Player> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return players
        .where((p) =>
            p.fullName.toLowerCase().contains(q) ||
            p.id.toLowerCase().contains(q) ||
            p.city.toLowerCase().contains(q))
        .toList();
  }

  static List<MatchRecord> matchesFor(String playerId) => const [];

  static List<RankingEntry> rankingsFor(String playerId) => const [];

  static List<OpponentRecord> opponentsFor(String playerId) => const [];

  static List<EventEntry> eventsFor(String playerId) => const [];

  static List<Membership> membershipsFor(String playerId) => const [];
}
