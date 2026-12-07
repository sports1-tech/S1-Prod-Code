/// Player display labels use the person's name only (no numeric suffix).
///
/// Registration stores the full legal-style name (`Yash Uttam Dubal`).
/// [format] shortens the middle name(s) to initials for lists and brackets
/// (`Yash U Dubal`) so similar names are easier to tell apart at a glance.
///
/// Older fixtures may still store `Name - 1234` on match sides; [bareName],
/// [codeOf], and [matches] keep those labels comparable to bare names.
class PlayerLabel {
  PlayerLabel._();

  static final _codeSuffix = RegExp(r'\s*-\s*(\d{4})\s*$');
  static final _ws = RegExp(r'\s+');

  /// Display form: `First M Last` (middle names → initials). [code] ignored.
  static String format(String name, [String code = '']) {
    final bare = bareName(name);
    if (bare.isEmpty) return code.trim();
    final parts =
        bare.split(_ws).where((p) => p.isNotEmpty).toList(growable: false);
    if (parts.isEmpty) return code.trim();
    if (parts.length == 1) return parts.first;
    if (parts.length == 2) return '${parts.first} ${parts.last}';
    final first = parts.first;
    final last = parts.last;
    final middles = parts
        .sublist(1, parts.length - 1)
        .map((p) => p.isEmpty ? '' : p[0].toUpperCase())
        .where((c) => c.isNotEmpty)
        .join(' ');
    if (middles.isEmpty) return '$first $last';
    return '$first $middles $last';
  }

  /// Join first + optional middle + last for storage (`Yash Uttam Dubal`).
  static String fullName(String first, String last, [String middle = '']) {
    final parts = <String>[
      first.trim(),
      middle.trim(),
      last.trim(),
    ].where((p) => p.isNotEmpty);
    return parts.join(' ');
  }

  /// True when [name] has both a first and last word.
  static bool hasFirstAndLast(String name) {
    final parts =
        bareName(name).split(_ws).where((p) => p.isNotEmpty).toList(growable: false);
    return parts.length >= 2;
  }

  /// Split a stored full name into first, middle, last.
  ///
  /// `Yash Uttam Dubal` → (Yash, Uttam, Dubal)
  /// `Yash Dubal` → (Yash, '', Dubal)
  static (String first, String middle, String last) splitName(String name) {
    final parts =
        bareName(name).split(_ws).where((p) => p.isNotEmpty).toList(growable: false);
    if (parts.isEmpty) return ('', '', '');
    if (parts.length == 1) return (parts.first, '', '');
    if (parts.length == 2) return (parts.first, '', parts.last);
    return (
      parts.first,
      parts.sublist(1, parts.length - 1).join(' '),
      parts.last,
    );
  }

  /// Strip a trailing ` - 1234` (or return [labeled] unchanged).
  static String bareName(String labeled) {
    final t = labeled.trim();
    if (t.isEmpty) return t;
    return t.replaceFirst(_codeSuffix, '').trim();
  }

  /// Strip ` - ####` from each partner on a side (`A - 1111 / B - 2222`).
  static String bareSide(String side) {
    final raw = side.trim();
    if (raw.isEmpty) return raw;
    final parts = raw
        .split('/')
        .map((p) => bareName(p.trim()))
        .where((p) => p.isNotEmpty)
        .toList(growable: false);
    if (parts.isEmpty) return bareName(raw);
    if (parts.length == 1) return parts.first;
    return parts.join(' / ');
  }

  /// The 4-digit code if [labeled] ends with ` - ####`.
  static String? codeOf(String labeled) {
    final m = _codeSuffix.firstMatch(labeled.trim());
    return m?.group(1);
  }

  static bool hasCode(String labeled) => codeOf(labeled) != null;

  /// True when [candidate] refers to the same person as [labeled].
  ///
  /// Matches full stored names and shortened display forms
  /// (`Yash Uttam Dubal` ↔ `Yash U Dubal`).
  static bool matches(String labeled, String candidate) {
    final a = labeled.trim().toLowerCase();
    final b = candidate.trim().toLowerCase();
    if (a.isEmpty || b.isEmpty) return false;
    if (a == b) return true;
    final codeA = codeOf(labeled);
    final codeB = codeOf(candidate);
    if (codeA != null && codeB != null) return codeA == codeB;
    final bareA = bareName(labeled).toLowerCase();
    final bareB = bareName(candidate).toLowerCase();
    if (bareA == bareB) return true;
    return format(bareA).toLowerCase() == format(bareB).toLowerCase();
  }
}
