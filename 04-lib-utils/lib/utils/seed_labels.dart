import '../models/tournament_models.dart';
import '../state/app_state.dart';
import 'player_label.dart';

/// Display helpers for organizer seed numbers next to player / team names.
abstract final class SeedLabels {
  static String format(String name, int? seed) {
    if (seed == null || seed < 1) return name;
    if (name == 'BYE' || name == 'TBD' || name.trim().isEmpty) return name;
    return '$seed · $name';
  }

  static int? seedForName(
    String tournamentId,
    LeaderboardCategory category,
    String displayName,
  ) {
    final name = displayName.trim();
    if (name.isEmpty || name == 'BYE' || name == 'TBD') return null;
    for (final r in AppState.instance
        .confirmedRegistrationsForCategory(tournamentId, category)) {
      if (PlayerLabel.matches(r.displayName, name) ||
          r.displayName == name) {
        return r.seed;
      }
    }
    return null;
  }

  static String labeled(
    String tournamentId,
    LeaderboardCategory category,
    String displayName,
  ) =>
      format(
        displayName,
        seedForName(tournamentId, category, displayName),
      );

  static String labeledMatchSide(LiveMatch match, String sideName) =>
      labeled(match.tournamentId, match.category, sideName);
}
