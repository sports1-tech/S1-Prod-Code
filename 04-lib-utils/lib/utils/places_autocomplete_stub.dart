export 'venue_text.dart' show isIndiaVenueText;

/// A single Google Places Autocomplete prediction.
class PlaceSuggestion {
  final String placeId;
  final String description;
  final String mainText;
  final String secondaryText;

  final String? mapsLink;

  const PlaceSuggestion({
    required this.placeId,
    required this.description,
    required this.mainText,
    this.secondaryText = '',
    this.mapsLink,
  });

  /// Opens this place in Google Maps.
  String get mapsUrl {
    final direct = mapsLink?.trim() ?? '';
    if (direct.isNotEmpty) return direct;
    return 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(description)}'
        '&query_place_id=${Uri.encodeComponent(placeId)}';
  }
}

/// Non-web: Places Autocomplete is unavailable.
bool get placesAutocompleteSupported => false;

String? lastPlacesError;

Future<void> ensurePlacesLibraryLoaded(String apiKey) async {}

Future<List<PlaceSuggestion>> fetchPlaceSuggestions(
  String input, {
  String? apiKey,
  String? sessionToken,
}) async =>
    const [];
