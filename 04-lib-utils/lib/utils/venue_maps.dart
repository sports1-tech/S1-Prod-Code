/// Builds / normalizes Google Maps links for a venue.
class VenueMaps {
  VenueMaps._();

  /// Search URL when the organizer only typed a name.
  static String searchUrl(String query) {
    final q = query.trim();
    if (q.isEmpty) return 'https://www.google.com/maps';
    return 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(q)}';
  }

  /// Prefer a pasted Maps share link; otherwise search by venue name.
  static String resolve({required String location, String? mapsUrl}) {
    final pasted = normalizePaste(mapsUrl);
    if (pasted != null) return pasted;
    return searchUrl(location);
  }

  /// Accepts full Maps URLs (maps.google.com, goo.gl/maps, maps.app.goo.gl).
  /// Returns null if empty or not a recognizable maps link.
  static String? normalizePaste(String? raw) {
    var text = (raw ?? '').trim();
    if (text.isEmpty) return null;

    if (!text.contains('://')) {
      text = 'https://$text';
    }

    final uri = Uri.tryParse(text);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }

    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();
    final googleMaps = host.contains('google.') &&
        (host.startsWith('maps.') ||
            path.contains('/maps') ||
            uri.queryParameters.containsKey('q') ||
            uri.queryParameters.containsKey('query') ||
            uri.queryParameters.containsKey('query_place_id'));
    final shortLink =
        host == 'maps.app.goo.gl' || host == 'goo.gl' || host.endsWith('g.page');

    if (!googleMaps && !shortLink) return null;
    return uri.toString();
  }
}
