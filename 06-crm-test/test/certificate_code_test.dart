import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/utils/e_certificate.dart';

void main() {
  test('certificate code matches the emailed PDF (functions/certificate.js)', () {
    expect(certificateCode('uid1', 't1'), 'SP1-BSAAXG');
    expect(
      certificateCode('Xy9AbCdeFgHiJkLmNoPqRsTuVw12', 'T1727890000000'),
      'SP1-N6G9K3',
    );
  });
}
