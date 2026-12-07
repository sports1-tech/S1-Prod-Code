// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;

/// Steps back through in-app browser history. Returns false when there is no
/// earlier sports1 page to return to.
///
/// Flutter tags each history entry it creates with an increasing
/// `serialCount` (stored as a double). 0 means this is the first app page in
/// the tab. On wasm / JS interop the state object is not always a Dart [Map],
/// so we read the field dynamically.
bool browserBack() {
  try {
    final serial = _serialCount(html.window.history.state);
    if (serial != null && serial > 0) {
      html.window.history.back();
      return true;
    }
  } catch (_) {
    // History access can throw in locked iframes; treat as no prior page.
  }
  return false;
}

int? _serialCount(Object? state) {
  if (state == null) return null;
  try {
    if (state is Map) {
      return _asInt(state['serialCount']);
    }
    // JsObject / browser History state from dart2wasm / dart2js.
    final dynamic dyn = state;
    return _asInt(dyn['serialCount']);
  } catch (_) {
    return null;
  }
}

int? _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}
