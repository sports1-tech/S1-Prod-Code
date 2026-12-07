import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/utils/participant_list_parser.dart';

void main() {
  test('parses singles CSV with a header row', () {
    const csv = 'Name,City\nAarav Shah,Pune\nNeha Patil,Mumbai\n';
    final result = parseParticipantList(
      filename: 'players.csv',
      bytes: csv.codeUnits,
      doubles: false,
    );
    expect(result.rows.map((r) => r.displayName), ['Aarav Shah', 'Neha Patil']);
  });

  test('parses one name per line', () {
    const txt = 'Rohit\nSneha\nKabir\n';
    final result = parseParticipantList(
      filename: 'list.txt',
      bytes: txt.codeUnits,
      doubles: false,
    );
    expect(result.rows.length, 3);
  });

  test('parses doubles CSV and slash pairs', () {
    const csv = 'Player 1,Partner\nA,B\nC / D,\n';
    final result = parseParticipantList(
      filename: 'md.csv',
      bytes: csv.codeUnits,
      doubles: true,
    );
    expect(result.rows.map((r) => r.displayName), ['A / B', 'C / D']);
  });

  test('keeps same names in the same file as separate entrants', () {
    const csv = 'Name\nYash Dubal\nYash Dubal\nNeha Patil\n';
    final result = parseParticipantList(
      filename: 'dup.csv',
      bytes: csv.codeUnits,
      doubles: false,
    );
    expect(result.rows.map((r) => r.playerName), [
      'Yash Dubal',
      'Yash Dubal',
      'Neha Patil',
    ]);
    expect(result.warnings, isEmpty);
  });

  test('parses xlsx spreadsheet with shared strings', () {
    final bytes = _minimalXlsx([
      ['Name'],
      ['Aarav Shah'],
      ['Neha Patil'],
    ]);
    final result = parseParticipantList(
      filename: 'players.xlsx',
      bytes: bytes,
      doubles: false,
    );
    expect(result.rows.map((r) => r.displayName), ['Aarav Shah', 'Neha Patil']);
  });
}

List<int> _minimalXlsx(List<List<String>> rows) {
  final shared = <String>[];
  final sharedIndex = <String, int>{};
  int idxFor(String value) =>
      sharedIndex.putIfAbsent(value, () {
        shared.add(value);
        return shared.length - 1;
      });

  final sheetRows = StringBuffer();
  for (var r = 0; r < rows.length; r++) {
    final cells = StringBuffer();
    for (var c = 0; c < rows[r].length; c++) {
      final col = String.fromCharCode(65 + c);
      final ref = '$col${r + 1}';
      final idx = idxFor(rows[r][c]);
      cells.write('<c r="$ref" t="s"><v>$idx</v></c>');
    }
    sheetRows.write('<row r="${r + 1}">$cells</row>');
  }

  final sharedXml = StringBuffer('<?xml version="1.0" encoding="UTF-8"?>'
      '<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">');
  for (final s in shared) {
    sharedXml.write('<si><t>$s</t></si>');
  }
  sharedXml.write('</sst>');

  final sheetXml = '<?xml version="1.0" encoding="UTF-8"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<sheetData>$sheetRows</sheetData></worksheet>';

  final archive = Archive()
    ..addFile(ArchiveFile('xl/sharedStrings.xml', sharedXml.length, sharedXml.toString().codeUnits))
    ..addFile(ArchiveFile('xl/worksheets/sheet1.xml', sheetXml.length, sheetXml.codeUnits));

  return ZipEncoder().encode(archive)!;
}
