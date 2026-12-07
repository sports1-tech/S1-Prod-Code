// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;

/// Holds a deep-link path across Google sign-in (survives a full page reload).
class ReturnTo {
  static const _key = 'sports1_return_to';

  static void save(String? path) {
    final value = _clean(path);
    if (value.isEmpty) {
      html.window.sessionStorage.remove(_key);
      return;
    }
    html.window.sessionStorage[_key] = value;
  }

  static String? peek() {
    final value = _clean(html.window.sessionStorage[_key]);
    return value.isEmpty ? null : value;
  }

  static String? take() {
    final value = peek();
    html.window.sessionStorage.remove(_key);
    return value;
  }

  static String _clean(String? path) {
    var value = (path ?? '').trim();
    if (value.isEmpty || value == '/' || value.startsWith('/login')) {
      return '';
    }
    if (!value.startsWith('/')) value = '/$value';
    return value;
  }
}
