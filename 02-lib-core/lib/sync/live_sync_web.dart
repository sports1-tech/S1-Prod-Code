// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;

/// Cross-tab live sync via localStorage.
///
/// When the organizer taps a score in Tab A, we write JSON to localStorage.
/// Tab B receives a `storage` event and rebuilds — same browser, real time.
/// (Different phones still need a backend like Firebase.)
class LiveSync {
  /// Bumped when production needs a clean slate so browsers drop stale demos.
  static const _key = 'sportsone_live_v2';

  static String? read() => html.window.localStorage[_key];

  static void write(String json) {
    html.window.localStorage[_key] = json;
  }

  static void clear() {
    html.window.localStorage.remove(_key);
  }

  static void listen(void Function(String json) onRemote) {
    html.window.onStorage.listen((event) {
      if (event.key != _key) return;
      final value = event.newValue;
      if (value == null || value.isEmpty) return;
      onRemote(value);
    });
  }
}
