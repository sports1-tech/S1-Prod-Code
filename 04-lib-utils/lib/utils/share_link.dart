import 'package:flutter/foundation.dart' show kIsWeb;

/// Absolute share URLs for the current origin (web) or a relative path.
class ShareLink {
  ShareLink._();

  static String match(String matchId) => _absolute('/match/${_seg(matchId)}');

  static String live(String tournamentId) =>
      _absolute('/live/${_seg(tournamentId)}');

  static String tournament(String tournamentId) =>
      _absolute('/tournament/${_seg(tournamentId)}');

  static String umpireDashboard(String tournamentId, String umpireId) =>
      _absolute('/tournament/${_seg(tournamentId)}/umpire/${_seg(umpireId)}');

  static String _seg(String id) => Uri.encodeComponent(id.trim());

  static String _absolute(String path) {
    if (!kIsWeb) return path;
    final base = Uri.base;
    final host = base.host.trim();
    if (host.isEmpty) {
      final origin = base.origin;
      if (origin.isEmpty || origin == 'null') return path;
      return '$origin$path';
    }
    final hidePort = !base.hasPort ||
        (base.scheme == 'https' && base.port == 443) ||
        (base.scheme == 'http' && base.port == 80);
    final port = hidePort ? '' : ':${base.port}';
    final scheme = base.scheme.isEmpty ? 'https' : base.scheme;
    return '$scheme://$host$port$path';
  }
}
