import 'package:flutter_test/flutter_test.dart';

import 'package:sportsone/utils/entity_id.dart';

void main() {
  test('keeps generated tournament ids intact', () {
    expect(normalizeEntityId('Tm5k2abc'), 'Tm5k2abc');
    expect(normalizeEntityId('  T0006  '), 'T0006');
  });

  test('decodes share-link path params', () {
    expect(normalizeEntityId('Tm5k2abc'), 'Tm5k2abc');
    expect(
      normalizeEntityId(Uri.encodeComponent('Tm5k2abc')),
      'Tm5k2abc',
    );
  });

  test('extracts id from a full tournament URL', () {
    expect(
      normalizeEntityId('https://sports1.co.in/tournament/T0006'),
      'T0006',
    );
    expect(normalizeEntityId('/tournament/T0006'), 'T0006');
  });
}
