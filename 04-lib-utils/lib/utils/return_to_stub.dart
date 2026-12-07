/// Holds a deep-link path across Google sign-in.
class ReturnTo {
  static String? _path;

  static void save(String? path) {
    final value = _clean(path);
    _path = value.isEmpty ? null : value;
  }

  static String? peek() => _path;

  static String? take() {
    final value = _path;
    _path = null;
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
