import '../models/tournament_models.dart';
import '../state/app_state.dart';

/// Badminton photos used as tournament and category covers.
class TournamentCovers {
  static const smash = 'assets/images/covers/cover_smash.webp';
  static const doubles = 'assets/images/covers/cover_doubles.webp';
  static const serve = 'assets/images/covers/cover_serve.webp';
  static const net = 'assets/images/covers/cover_net.webp';
  static const shuttle = 'assets/images/covers/cover_shuttle.webp';
  static const night = 'assets/images/covers/cover_night.webp';

  static const assets = <String>[
    smash,
    doubles,
    shuttle,
    night,
    serve,
    net,
    'assets/images/live_match_arena.webp',
    'assets/images/live_tournament_cover.webp',
    'assets/images/live_tournament_cover_wood.webp',
  ];

  /// Singles → one player smash/serve; doubles → pair action; mixed → net duel.
  static String forCategory(LeaderboardCategory category) {
    if (category.kind == CategoryEventKind.mixedDoubles) return net;
    if (category.isDoubles) return doubles;
    // Men's / boys singles: jump smash. Women's / girls: serve. Others: night.
    return switch (category.kind) {
      CategoryEventKind.mensSingles ||
      CategoryEventKind.boysSingles =>
        smash,
      CategoryEventKind.womensSingles ||
      CategoryEventKind.girlsSingles =>
        serve,
      _ => night,
    };
  }

  static String forTournament(String id) {
    final ids = AppState.instance.tournaments
        .where((t) => !t.isFriendly && t.status != TournamentStatus.draft)
        .map((t) => t.id)
        .toList()
      ..sort();
    var index = ids.indexOf(id);
    if (index < 0) index = id.hashCode.abs();
    return assets[index % assets.length];
  }
}
