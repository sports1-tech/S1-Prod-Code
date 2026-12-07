import '../models/tournament_models.dart';
import '../theme/app_theme.dart';

/// A participation certificate derived from a completed tournament registration.
class ECertificate {
  final String tournamentId;
  final String playerName;
  final String tournamentName;
  final String issuedOn;
  final String place;
  final String categories;
  final String code;
  final String email;
  final DateTime ended;

  const ECertificate({
    required this.tournamentId,
    required this.playerName,
    required this.tournamentName,
    required this.issuedOn,
    required this.place,
    required this.categories,
    required this.code,
    required this.email,
    required this.ended,
  });

  String get fileName {
    String slug(String value) {
      final cleaned = value
          .trim()
          .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')
          .replaceAll(RegExp(r'^-+|-+$'), '');
      return cleaned.isEmpty ? 'certificate' : cleaned;
    }

    return 'sports1-${slug(playerName)}-${slug(tournamentName)}.png';
  }
}

/// Stable public code, same player and tournament always produce the same one.
String certificateCode(String userId, String tournamentId) {
  var hash = 0;
  for (final unit in '$userId|$tournamentId'.codeUnits) {
    hash = (hash * 33 + unit) & 0x7fffffff;
  }
  return 'SP1-${hash.toRadixString(36).toUpperCase().padLeft(6, '0').substring(0, 6)}';
}

/// One certificate per completed tournament the player registered for.
List<ECertificate> certificatesFor({
  required String userId,
  required String accountName,
  required String email,
  required Iterable<Registration> registrations,
  required Tournament? Function(String id) tournamentById,
}) {
  final byTournament = <String, List<Registration>>{};
  for (final registration in registrations) {
    if (registration.userId != userId) continue;
    byTournament.putIfAbsent(registration.tournamentId, () => []).add(registration);
  }

  final certificates = <ECertificate>[];
  for (final entry in byTournament.entries) {
    final tournament = tournamentById(entry.key);
    if (tournament == null) continue;
    if (tournament.isFriendly) continue;
    if (tournament.status != TournamentStatus.completed) continue;

    final regs = entry.value;
    final playerName = regs
        .map((r) => r.playerLabel.trim())
        .firstWhere((name) => name.isNotEmpty, orElse: () => accountName.trim());
    final categories = <String>[];
    for (final registration in regs) {
      final label = registration.category.label;
      if (!categories.contains(label)) categories.add(label);
    }

    certificates.add(ECertificate(
      tournamentId: tournament.id,
      playerName: playerName.isEmpty ? accountName : playerName,
      tournamentName: tournament.name,
      issuedOn: Fmt.date(tournament.end),
      place: tournament.location.trim(),
      categories: categories.join(' · '),
      code: certificateCode(userId, tournament.id),
      email: email,
      ended: tournament.end,
    ));
  }

  certificates.sort((a, b) => b.ended.compareTo(a.ended));
  return certificates;
}
