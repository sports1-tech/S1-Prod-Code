/// Stable ids from share URLs / go_router path params.
String normalizeEntityId(String? raw) {
  var value = (raw ?? '').trim();
  if (value.isEmpty) return '';
  try {
    value = Uri.decodeComponent(value).trim();
  } catch (_) {}
  if (value.contains('://') || value.startsWith('/tournament/')) {
    final uri = Uri.tryParse(value.startsWith('/') ? 'https://x$value' : value);
    final segments = uri?.pathSegments ?? const <String>[];
    if (segments.isNotEmpty) {
      final last = segments.last.trim();
      if (last.isNotEmpty) return last;
    }
  }
  return value;
}
