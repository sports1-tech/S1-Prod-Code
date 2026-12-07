import 'package:archive/archive.dart';

/// One player (or doubles pair) parsed from a CSV / Word list.
class ParsedParticipant {
  final String playerName;
  final String? partnerName;

  const ParsedParticipant({required this.playerName, this.partnerName});

  String get displayName {
    final partner = partnerName?.trim();
    if (partner != null && partner.isNotEmpty) {
      return '${playerName.trim()} / $partner';
    }
    return playerName.trim();
  }
}

class ParticipantParseResult {
  final List<ParsedParticipant> rows;
  final List<String> warnings;

  const ParticipantParseResult({required this.rows, this.warnings = const []});
}

/// Shown in the upload button and empty-state hints.
const String participantUploadFormatsHint =
    'CSV, Excel (.xlsx, .xls), Word (.doc, .docx), OpenDocument (.ods), or plain text (.txt)';

/// Max upload size for participant list files.
const int participantUploadMaxBytes = 5 * 1024 * 1024;

/// Reads a CSV, Excel, Word, ODS, or plain-text participant list.
ParticipantParseResult parseParticipantList({
  required String filename,
  required List<int> bytes,
  required bool doubles,
}) {
  if (bytes.isEmpty) {
    throw StateError('That file is empty.');
  }

  final lower = filename.toLowerCase();
  final ext = _fileExtension(lower);

  List<String> lines;
  var fromWord = false;

  if (ext == 'xlsx' || ext == 'xlsm' || ext == 'xltx' || ext == 'xltm') {
    lines = extractXlsxLines(bytes);
  } else if (ext == 'xls') {
    lines = linesFromText(extractBinarySpreadsheetText(bytes));
  } else if (ext == 'ods') {
    lines = extractOdsLines(bytes);
  } else if (ext == 'docx') {
    lines = linesFromText(extractDocxPlainText(bytes));
    fromWord = true;
  } else if (ext == 'doc' || _isOleCompound(bytes)) {
    lines = linesFromText(extractBinaryDocText(bytes));
    fromWord = true;
  } else if (_isZip(bytes)) {
    lines = _linesFromZipArchive(bytes, setFromWord: (v) => fromWord = v);
  } else {
    lines = linesFromText(decodePlainText(bytes));
  }

  if (lines.isEmpty) {
    throw StateError('No names found in that file.');
  }

  return _parseLines(
    lines,
    doubles: doubles,
    fromWord: fromWord,
  );
}

List<String> linesFromText(String text) {
  return text
      .split(RegExp(r'\r\n|\n|\r'))
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty && !l.startsWith('#'))
      .toList();
}

List<String> _linesFromZipArchive(
  List<int> bytes, {
  required void Function(bool) setFromWord,
}) {
  try {
    return extractXlsxLines(bytes);
  } catch (_) {}
  try {
    final ods = extractOdsLines(bytes);
    if (ods.isNotEmpty) return ods;
  } catch (_) {}
  setFromWord(true);
  return linesFromText(extractDocxPlainText(bytes));
}

String _fileExtension(String lowerName) {
  final dot = lowerName.lastIndexOf('.');
  if (dot <= 0 || dot == lowerName.length - 1) return '';
  return lowerName.substring(dot + 1);
}

String decodePlainText(List<int> bytes) {
  var start = 0;
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    start = 3;
  }
  return String.fromCharCodes(bytes.sublist(start));
}

bool _isZip(List<int> bytes) =>
    bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4B;

bool _isOleCompound(List<int> bytes) =>
    bytes.length >= 4 &&
    bytes[0] == 0xD0 &&
    bytes[1] == 0xCF &&
    bytes[2] == 0x11 &&
    bytes[3] == 0xE0;

/// Pulls paragraph text from a .docx (Office Open XML) file.
String extractDocxPlainText(List<int> bytes) {
  Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw StateError('Could not read that Word file. Save it as CSV and try again.');
  }
  final file = archive.files.where((f) => f.name == 'word/document.xml');
  if (file.isEmpty) {
    throw StateError('That Word file has no document text. Save it as CSV and try again.');
  }
  final xml = String.fromCharCodes(file.first.content);
  return xml
      .replaceAll(RegExp(r'</w:p[^>]*>'), '\n')
      .replaceAll(RegExp(r'<w:tab[^/]*/>'), '\t')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'");
}

/// Best-effort text from a legacy .doc (binary Word).
String extractBinaryDocText(List<int> bytes) {
  final out = StringBuffer();
  final run = StringBuffer();

  void flush() {
    final s = run.toString().trim();
    if (s.length >= 2) out.writeln(s);
    run.clear();
  }

  for (final b in bytes) {
    if (b == 0) continue;
    if (b >= 32 && b < 127) {
      run.writeCharCode(b);
    } else {
      flush();
    }
  }
  flush();
  return out.toString();
}

/// Best-effort text from a legacy .xls (binary Excel).
String extractBinarySpreadsheetText(List<int> bytes) {
  final out = StringBuffer();
  final run = StringBuffer();

  void flush() {
    final s = run.toString().trim();
    if (s.length >= 2) out.writeln(s);
    run.clear();
  }

  for (final b in bytes) {
    if (b == 0) continue;
    if (b >= 32 && b < 127) {
      run.writeCharCode(b);
    } else {
      flush();
    }
  }
  flush();
  return out.toString();
}

/// Reads the first worksheet from an .xlsx / .xlsm file as tab-separated rows.
List<String> extractXlsxLines(List<int> bytes) {
  Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw StateError(
      'Could not read that Excel file. Save it as CSV and try again.',
    );
  }

  final sharedXml = _archiveText(archive, 'xl/sharedStrings.xml');
  final shared = sharedXml == null ? <String>[] : _parseXlsxSharedStrings(sharedXml);

  final sheetPath = _firstXlsxSheetPath(archive);
  if (sheetPath == null) {
    throw StateError(
      'That Excel file has no worksheet data. Save it as CSV and try again.',
    );
  }

  final sheetXml = _archiveText(archive, sheetPath);
  if (sheetXml == null) {
    throw StateError('Could not read worksheet data from that Excel file.');
  }

  return _parseXlsxSheetRows(sheetXml, shared);
}

/// Reads table rows from an OpenDocument Spreadsheet (.ods).
List<String> extractOdsLines(List<int> bytes) {
  Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw StateError(
      'Could not read that spreadsheet. Save it as CSV and try again.',
    );
  }

  final content = _archiveText(archive, 'content.xml');
  if (content == null) {
    throw StateError('That OpenDocument file has no spreadsheet data.');
  }

  return _parseOdsContent(content);
}

String? _archiveText(Archive archive, String path) {
  final normalized = path.replaceAll('\\', '/');
  for (final file in archive.files) {
    if (file.name.replaceAll('\\', '/') == normalized) {
      return String.fromCharCodes(file.content);
    }
  }
  return null;
}

String? _firstXlsxSheetPath(Archive archive) {
  const preferred = 'xl/worksheets/sheet1.xml';
  for (final file in archive.files) {
    final name = file.name.replaceAll('\\', '/');
    if (name == preferred) return name;
  }
  for (final file in archive.files) {
    final name = file.name.replaceAll('\\', '/');
    if (name.startsWith('xl/worksheets/sheet') && name.endsWith('.xml')) {
      return name;
    }
  }
  return null;
}

List<String> _parseXlsxSharedStrings(String xml) {
  final strings = <String>[];
  final siPattern = RegExp(r'<si[^>]*>(.*?)</si>', dotAll: true);
  for (final match in siPattern.allMatches(xml)) {
    final inner = match.group(1)!;
    final textParts = RegExp(r'<t[^>]*>([^<]*)</t>')
        .allMatches(inner)
        .map((m) => m.group(1)!)
        .join();
    strings.add(_decodeXmlEntities(textParts));
  }
  return strings;
}

List<String> _parseXlsxSheetRows(String xml, List<String> shared) {
  final rows = <String>[];
  final rowPattern = RegExp(r'<row[^>]*>(.*?)</row>', dotAll: true);
  for (final rowMatch in rowPattern.allMatches(xml)) {
    final rowXml = rowMatch.group(1)!;
    final cells = <int, String>{};
    final cellPattern = RegExp(r'<c([^>]*)>(.*?)</c>', dotAll: true);
    for (final cellMatch in cellPattern.allMatches(rowXml)) {
      final attrs = cellMatch.group(1)!;
      final body = cellMatch.group(2)!;
      final ref = RegExp(r'r="([A-Z]+)\d+"').firstMatch(attrs)?.group(1);
      final col = ref == null ? cells.length : _xlsxColumnIndex(ref);
      final value = _xlsxCellValue(attrs, body, shared);
      if (value != null && value.isNotEmpty) {
        cells[col] = value;
      }
    }
    if (cells.isEmpty) continue;
    final maxCol = cells.keys.reduce((a, b) => a > b ? a : b);
    final values = <String>[];
    for (var c = 0; c <= maxCol; c++) {
      values.add(cells[c] ?? '');
    }
    while (values.isNotEmpty && values.last.isEmpty) {
      values.removeLast();
    }
    if (values.any((v) => v.isNotEmpty)) {
      rows.add(values.join('\t'));
    }
  }
  return rows;
}

int _xlsxColumnIndex(String letters) {
  var index = 0;
  for (var i = 0; i < letters.length; i++) {
    index = index * 26 + (letters.codeUnitAt(i) - 64);
  }
  return index - 1;
}

String? _xlsxCellValue(String attrs, String body, List<String> shared) {
  final type = RegExp(r'\bt="([^"]+)"').firstMatch(attrs)?.group(1);
  final inline = RegExp(r'<is>.*?<t[^>]*>([^<]*)</t>', dotAll: true)
      .firstMatch(body)
      ?.group(1);
  if (inline != null) return _decodeXmlEntities(inline);

  final raw = RegExp(r'<v>([^<]*)</v>').firstMatch(body)?.group(1);
  if (raw == null) return null;
  if (type == 's') {
    final idx = int.tryParse(raw);
    if (idx != null && idx >= 0 && idx < shared.length) {
      return shared[idx];
    }
  }
  return raw;
}

List<String> _parseOdsContent(String xml) {
  final rows = <String>[];
  final rowPattern = RegExp(
    r'<table:table-row[^>]*>(.*?)</table:table-row>',
    dotAll: true,
  );
  for (final rowMatch in rowPattern.allMatches(xml)) {
    final rowXml = rowMatch.group(1)!;
    final values = <String>[];
    final cellPattern = RegExp(
      r'<table:table-cell[^>]*>(.*?)</table:table-cell>',
      dotAll: true,
    );
    for (final cellMatch in cellPattern.allMatches(rowXml)) {
      final cellXml = cellMatch.group(1)!;
      final text = RegExp(r'<text:p[^>]*>([^<]*)</text:p>')
          .allMatches(cellXml)
          .map((m) => m.group(1)!)
          .join(' ')
          .trim();
      values.add(_decodeXmlEntities(text));
    }
    if (values.any((v) => v.isNotEmpty)) {
      rows.add(values.join('\t'));
    }
  }
  return rows;
}

String _decodeXmlEntities(String value) {
  return value
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'");
}

ParticipantParseResult _parseLines(
  List<String> lines, {
  required bool doubles,
  required bool fromWord,
}) {
  final delimiter = _guessDelimiter(lines);
  final cells = lines.map((l) => _splitCsvLine(l, delimiter)).toList();

  var start = 0;
  var nameCol = 0;
  var partnerCol = doubles ? 1 : -1;

  if (cells.isNotEmpty && _looksLikeHeader(cells.first)) {
    final header = [for (final c in cells.first) c.trim().toLowerCase()];
    nameCol = _headerIndex(header, const [
          'name',
          'player',
          'player name',
          'playername',
          'participant',
          'full name',
          'player 1',
          'player1',
          'p1',
        ]) ??
        0;
    if (doubles) {
      partnerCol = _headerIndex(header, const [
            'partner',
            'partner name',
            'player 2',
            'player2',
            'p2',
          ]) ??
          (header.length > 1 ? 1 : -1);
    }
    start = 1;
  }

  final rows = <ParsedParticipant>[];
  final warnings = <String>[];

  for (var i = start; i < cells.length; i++) {
    final cols = cells[i];
    if (cols.every((c) => c.trim().isEmpty)) continue;

    var player = nameCol < cols.length ? cols[nameCol].trim() : '';
    String? partner =
        partnerCol >= 0 && partnerCol < cols.length ? cols[partnerCol].trim() : null;

    if (player.isEmpty && cols.isNotEmpty) {
      player = cols.first.trim();
    }

    if (partner == null || partner.isEmpty) {
      final split = _splitPair(player);
      if (split != null) {
        player = split.$1;
        partner = split.$2;
      }
    }

    if (fromWord && !_looksLikePersonName(player)) {
      continue;
    }

    if (player.isEmpty) {
      warnings.add('Skipped a blank row');
      continue;
    }

    if (doubles && (partner == null || partner.isEmpty)) {
      warnings.add('Skipped "$player" — partner name required for doubles');
      continue;
    }

    // Same display names are allowed — two people can share a name.
    // Each gets a unique player code when added to the tournament.
    rows.add(
      ParsedParticipant(
        playerName: player,
        partnerName: doubles ? partner : null,
      ),
    );
  }

  if (rows.isEmpty) {
    throw StateError(
      'No valid participants found. Use a list with a Name column'
      '${doubles ? ' and a Partner column' : ''}, or one name per line. '
      'Supported formats: $participantUploadFormatsHint.',
    );
  }

  return ParticipantParseResult(rows: rows, warnings: warnings);
}

String _guessDelimiter(List<String> lines) {
  final sample = lines.take(8).join('\n');
  final commas = ','.allMatches(sample).length;
  final semis = ';'.allMatches(sample).length;
  final tabs = '\t'.allMatches(sample).length;
  if (tabs > commas && tabs > semis) return '\t';
  if (semis > commas) return ';';
  return ',';
}

List<String> _splitCsvLine(String line, String delimiter) {
  final out = <String>[];
  final buf = StringBuffer();
  var inQuotes = false;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (c == '"') {
      if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
        buf.write('"');
        i++;
      } else {
        inQuotes = !inQuotes;
      }
    } else if (!inQuotes && c == delimiter) {
      out.add(buf.toString());
      buf.clear();
    } else {
      buf.write(c);
    }
  }
  out.add(buf.toString());
  return out;
}

bool _looksLikeHeader(List<String> cols) {
  final joined = cols.map((c) => c.trim().toLowerCase()).join('|');
  return RegExp(
    r'\b(name|player|participant|partner|player\s*1|player\s*2)\b',
  ).hasMatch(joined);
}

int? _headerIndex(List<String> header, List<String> aliases) {
  for (var i = 0; i < header.length; i++) {
    if (aliases.contains(header[i])) return i;
  }
  return null;
}

(String, String)? _splitPair(String value) {
  for (final sep in [' / ', '/', ' & ', ' and ']) {
    final i = value.indexOf(sep);
    if (i > 0) {
      final a = value.substring(0, i).trim();
      final b = value.substring(i + sep.length).trim();
      if (a.isNotEmpty && b.isNotEmpty) return (a, b);
    }
  }
  return null;
}

bool _looksLikePersonName(String value) {
  final t = value.trim();
  if (t.length < 2 || t.length > 80) return false;
  final lower = t.toLowerCase();
  const junk = {
    'microsoft',
    'microsoft word',
    'normal',
    'times new roman',
    'calibri',
    'arial',
    'heading',
    'title',
    'toc',
    'hyperlink',
  };
  if (junk.contains(lower)) return false;
  return RegExp(r'[A-Za-z]').hasMatch(t);
}
