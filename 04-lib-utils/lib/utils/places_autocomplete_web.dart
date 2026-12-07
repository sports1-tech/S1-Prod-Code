// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:js' as js;
import 'dart:js_util' as js_util;

import 'venue_text.dart';

export 'venue_text.dart' show isIndiaVenueText;

/// Last Places error (load failure or REQUEST_DENIED), for the venue field.
String? lastPlacesError;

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

bool get placesAutocompleteSupported => true;

Completer<void>? _loading;
bool _ready = false;

bool _mapsPlacesReady() {
  final google = js.context['google'];
  if (google == null) return false;
  final maps = google['maps'];
  if (maps == null) return false;
  return maps['places'] != null;
}

/// Loads the Maps JavaScript API + Places library once.
Future<void> ensurePlacesLibraryLoaded(String apiKey) async {
  final key = apiKey.trim();
  if (key.isEmpty) {
    lastPlacesError = 'Google Maps API key is empty';
    throw StateError(lastPlacesError!);
  }
  if (_ready || _mapsPlacesReady()) {
    _ready = true;
    lastPlacesError = null;
    return;
  }
  if (_loading != null) return _loading!.future;

  final completer = Completer<void>();
  _loading = completer;

  js.context['sports1PlacesReady'] = js.allowInterop(() {
    _ready = true;
    lastPlacesError = null;
    if (!completer.isCompleted) completer.complete();
  });
  js.context['sports1PlacesFailed'] = js.allowInterop((dynamic err) {
    lastPlacesError = 'Google Maps Places failed to load: $err';
    if (!completer.isCompleted) {
      completer.completeError(StateError(lastPlacesError!));
    }
  });
  js.context['gm_authFailure'] = js.allowInterop(() {
    lastPlacesError =
        'Maps API key was rejected. Enable Maps JavaScript API + Places API '
        'and allow this site on the key’s HTTP referrers '
        '(https://localhost:8443/* and your live domain).';
    if (!completer.isCompleted) {
      completer.completeError(StateError(lastPlacesError!));
    }
  });

  final existing = html.document.querySelector('#sports1-maps-places');
  if (existing == null) {
    final script = html.ScriptElement()
      ..id = 'sports1-maps-places'
      ..async = true
      ..src =
          'https://maps.googleapis.com/maps/api/js?key=${Uri.encodeQueryComponent(key)}'
          '&libraries=places&callback=sports1PlacesReady&v=weekly';
    script.onError.listen((_) {
      lastPlacesError =
          'Could not load Google Maps. Check the API key and that Maps '
          'JavaScript API + Places API are enabled.';
      if (!completer.isCompleted) {
        completer.completeError(StateError(lastPlacesError!));
      }
    });
    html.document.head!.append(script);
  } else if (_mapsPlacesReady()) {
    _ready = true;
    if (!completer.isCompleted) completer.complete();
  }

  try {
    await completer.future.timeout(const Duration(seconds: 20));
  } finally {
    _loading = null;
  }
}

/// Fetches venue suggestions in **India only** (Google / Photon / Nominatim).
Future<List<PlaceSuggestion>> fetchPlaceSuggestions(
  String input, {
  String? apiKey,
  String? sessionToken,
}) async {
  final typed = input.trim();
  if (typed.length < 2) return const [];
  final q = qualifyVenueQuery(typed);
  final mumbaiFirst = venueQueryPrefersMumbai(typed);

  final key = (apiKey ?? '').trim();
  if (key.isNotEmpty) {
    try {
      final google = await _fetchGooglePlaces(
        q,
        key,
        mumbaiFirst: mumbaiFirst,
        sessionToken: sessionToken,
      ).timeout(const Duration(seconds: 5), onTimeout: () => const []);
      if (google.isNotEmpty) {
        lastPlacesError = null;
        return google;
      }
    } catch (e) {
      lastPlacesError ??= e.toString();
    }
  }

  try {
    final osm = await _fetchPhoton(q, mumbaiFirst: mumbaiFirst);
    if (osm.isNotEmpty) {
      lastPlacesError = null;
      return osm;
    }
  } catch (e) {
    lastPlacesError = 'Venue lookup failed: $e';
  }

  try {
    final nominatim = await _fetchNominatim(q, mumbaiFirst: mumbaiFirst);
    if (nominatim.isNotEmpty) {
      lastPlacesError = null;
      return nominatim;
    }
  } catch (e) {
    lastPlacesError ??= 'Venue lookup failed: $e';
  }

  lastPlacesError ??=
      'No India venues found. Search a place in India, or paste an India Google Maps link.';
  return const [];
}

Future<List<PlaceSuggestion>> _fetchGooglePlaces(
  String q,
  String key, {
  required bool mumbaiFirst,
  String? sessionToken,
}) async {
  await ensurePlacesLibraryLoaded(key);
  if (!_mapsPlacesReady()) return const [];

  try {
    final modern = await _fetchNewPlaces(q, mumbaiFirst: mumbaiFirst);
    if (modern != null && modern.isNotEmpty) return modern;
  } catch (_) {}

  return _fetchLegacyPlaces(
    q,
    mumbaiFirst: mumbaiFirst,
    sessionToken: sessionToken,
  );
}

Future<List<PlaceSuggestion>> _fetchPhoton(
  String q, {
  required bool mumbaiFirst,
}) async {
  // India bounding box, with Mumbai ranked first unless another city was typed.
  final uri = Uri.https('photon.komoot.io', '/api', {
    'q': q,
    'limit': '8',
    'lang': 'en',
    'bbox': '68.0,6.0,97.5,37.5',
    if (mumbaiFirst) 'lat': '$mumbaiCenterLat',
    if (mumbaiFirst) 'lon': '$mumbaiCenterLng',
  });
  final req = await html.HttpRequest.request(
    uri.toString(),
    method: 'GET',
    requestHeaders: const {'Accept': 'application/json'},
  ).timeout(const Duration(seconds: 8));
  final text = req.responseText ?? '';
  if (text.isEmpty) return const [];
  final decoded = jsonDecode(text);
  if (decoded is! Map) return const [];
  final features = decoded['features'];
  if (features is! List) return const [];

  final list = <PlaceSuggestion>[];
  for (final feature in features) {
    if (feature is! Map) continue;
    final props = feature['properties'];
    final geom = feature['geometry'];
    if (props is! Map) continue;

    final country = '${props['country'] ?? ''}'.trim().toLowerCase();
    final countryCode = '${props['countrycode'] ?? ''}'.trim().toLowerCase();
    if (countryCode != 'in' && country != 'india') continue;

    final name = '${props['name'] ?? ''}'.trim();
    final city =
        '${props['city'] ?? props['district'] ?? props['locality'] ?? ''}'.trim();
    final state = '${props['state'] ?? ''}'.trim();
    final osmId = '${props['osm_id'] ?? ''}';
    final osmType = '${props['osm_type'] ?? ''}';
    if (name.isEmpty && osmId.isEmpty) continue;

    final secondary = [
      city,
      state,
      'India',
    ].where((part) => part.isNotEmpty).join(', ');
    final description = [
      if (name.isNotEmpty) name,
      if (secondary.isNotEmpty) secondary,
    ].join(', ');
    if (description.isEmpty) continue;

    String? mapsLink;
    if (geom is Map && geom['coordinates'] is List) {
      final coords = geom['coordinates'] as List;
      if (coords.length >= 2) {
        final lng = (coords[0] as num).toDouble();
        final lat = (coords[1] as num).toDouble();
        mapsLink =
            'https://www.google.com/maps/search/?api=1&query=$lat,$lng';
      }
    }

    list.add(
      PlaceSuggestion(
        placeId: osmType.isEmpty ? osmId : 'osm:$osmType:$osmId',
        description: description,
        mainText: name.isEmpty ? description : name,
        secondaryText: secondary,
        mapsLink: mapsLink,
      ),
    );
  }
  return list;
}

Future<List<PlaceSuggestion>> _fetchNominatim(
  String q, {
  required bool mumbaiFirst,
}) async {
  final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
    'q': q,
    'format': 'json',
    'addressdetails': '1',
    'limit': '6',
    'countrycodes': 'in',
    if (mumbaiFirst) 'viewbox': '72.75,19.35,73.15,18.85',
  });
  final req = await html.HttpRequest.request(
    uri.toString(),
    method: 'GET',
    requestHeaders: const {
      'Accept': 'application/json',
    },
  ).timeout(const Duration(seconds: 8));
  final text = req.responseText ?? '';
  if (text.isEmpty) return const [];
  final decoded = jsonDecode(text);
  if (decoded is! List) return const [];

  final list = <PlaceSuggestion>[];
  for (final item in decoded) {
    if (item is! Map) continue;
    final display = '${item['display_name'] ?? ''}'.trim();
    if (display.isEmpty) continue;
    final placeId = '${item['place_id'] ?? item['osm_id'] ?? display}';
    final lat = item['lat'];
    final lon = item['lon'];
    final parts = display.split(', ');
    final main = parts.isNotEmpty ? parts.first : display;
    final secondary =
        parts.length > 1 ? parts.skip(1).take(3).join(', ') : '';
    String? mapsLink;
    if (lat != null && lon != null) {
      mapsLink =
          'https://www.google.com/maps/search/?api=1&query=$lat,$lon';
    }
    list.add(
      PlaceSuggestion(
        placeId: 'nominatim:$placeId',
        description: display,
        mainText: main,
        secondaryText: secondary,
        mapsLink: mapsLink,
      ),
    );
  }
  return list;
}

Map<String, dynamic> _placesBias({required bool mumbaiFirst}) {
  if (mumbaiFirst) {
    return {
      'center': {'lat': mumbaiCenterLat, 'lng': mumbaiCenterLng},
      'radius': 45000,
    };
  }
  return {
    'center': {'lat': 22.5, 'lng': 79.0},
    'radius': 1600000,
  };
}

Future<List<PlaceSuggestion>?> _fetchNewPlaces(
  String q, {
  required bool mumbaiFirst,
}) async {
  final maps = js.context['google']?['maps'];
  if (maps == null) return null;
  final importLibrary = maps['importLibrary'];
  if (importLibrary == null) return null;

  await js_util.promiseToFuture<dynamic>(
    maps.callMethod('importLibrary', ['places']),
  );

  final suggestionType = js.context['google']['maps']['places']
      ?['AutocompleteSuggestion'];
  if (suggestionType == null) return null;
  if (suggestionType['fetchAutocompleteSuggestions'] == null) return null;

  final request = js.JsObject.jsify({
    'input': q,
    'includedRegionCodes': ['in'],
    'locationBias': _placesBias(mumbaiFirst: mumbaiFirst),
  });
  final raw = await js_util.promiseToFuture<dynamic>(
    suggestionType.callMethod('fetchAutocompleteSuggestions', [request]),
  );
  if (raw == null) return const [];

  final suggestions = js_util.getProperty(raw, 'suggestions');
  if (suggestions == null) return const [];
  final len = js_util.getProperty(suggestions, 'length') as int? ?? 0;
  final list = <PlaceSuggestion>[];
  for (var i = 0; i < len; i++) {
    final item = js_util.getProperty(suggestions, i);
    if (item == null) continue;
    final pred = js_util.getProperty(item, 'placePrediction');
    if (pred == null) continue;
    final placeId = (js_util.getProperty(pred, 'placeId') as String?) ?? '';
    final textObj = js_util.getProperty(pred, 'text');
    final description = textObj == null
        ? ''
        : ((js_util.getProperty(textObj, 'text') as String?) ?? '');
    final mainObj = js_util.getProperty(pred, 'mainText');
    final mainText = mainObj == null
        ? description
        : ((js_util.getProperty(mainObj, 'text') as String?) ?? description);
    final secObj = js_util.getProperty(pred, 'secondaryText');
    final secondary = secObj == null
        ? ''
        : ((js_util.getProperty(secObj, 'text') as String?) ?? '');
    if (placeId.isEmpty) continue;
    list.add(
      PlaceSuggestion(
        placeId: placeId,
        description: description.isEmpty ? mainText : description,
        mainText: mainText,
        secondaryText: secondary,
      ),
    );
  }
  lastPlacesError = null;
  return list;
}

Future<List<PlaceSuggestion>> _fetchLegacyPlaces(
  String q, {
  required bool mumbaiFirst,
  String? sessionToken,
}) async {
  final service = js.JsObject(
    js.context['google']['maps']['places']['AutocompleteService'] as js.JsFunction,
  );

  final bias = _placesBias(mumbaiFirst: mumbaiFirst);
  final center = bias['center'] as Map<String, double>;
  final latLngCtor = js.context['google']['maps']['LatLng'];
  final request = <String, dynamic>{
    'input': q,
    'componentRestrictions': {'country': 'in'},
    'location': js.JsObject(latLngCtor as js.JsFunction, [
      center['lat'],
      center['lng'],
    ]),
    'radius': bias['radius'],
  };
  if (sessionToken != null && sessionToken.isNotEmpty) {
    request['sessionToken'] = sessionToken;
  }

  final completer = Completer<List<PlaceSuggestion>>();
  service.callMethod('getPlacePredictions', [
    js.JsObject.jsify(request),
    js.allowInterop((dynamic results, dynamic status) {
      final statusText = status?.toString() ?? '';
      final ok = statusText == 'OK';
      if (statusText == 'ZERO_RESULTS') {
        lastPlacesError = null;
        completer.complete(const []);
        return;
      }
      if (!ok || results == null) {
        if (statusText.contains('REQUEST_DENIED') ||
            statusText.contains('INVALID_REQUEST')) {
          lastPlacesError =
              'Places suggestions were denied ($statusText). Enable Places API '
              '(New or legacy) for this API key in Google Cloud.';
        } else {
          lastPlacesError = 'Places lookup failed ($statusText).';
        }
        completer.complete(const []);
        return;
      }
      lastPlacesError = null;
      final list = <PlaceSuggestion>[];
      final len = results['length'] as int? ?? 0;
      for (var i = 0; i < len; i++) {
        final item = results[i];
        if (item == null) continue;
        final structured = item['structured_formatting'];
        list.add(
          PlaceSuggestion(
            placeId: (item['place_id'] as String?) ?? '',
            description: (item['description'] as String?) ?? '',
            mainText: (structured?['main_text'] as String?) ??
                (item['description'] as String?) ??
                '',
            secondaryText: (structured?['secondary_text'] as String?) ?? '',
          ),
        );
      }
      completer.complete(list.where((p) => p.placeId.isNotEmpty).toList());
    }),
  ]);

  return completer.future.timeout(
    const Duration(seconds: 8),
    onTimeout: () {
      lastPlacesError = 'Places lookup timed out';
      return const [];
    },
  );
}
