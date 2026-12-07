// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;

/// Tiny key/value store for the local auth session.
class SessionStore {
  static String? read(String key) => html.window.localStorage[key];

  static void write(String key, String value) {
    html.window.localStorage[key] = value;
  }

  static void clear(String key) {
    html.window.localStorage.remove(key);
  }
}
