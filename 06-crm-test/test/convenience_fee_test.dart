import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/config/app_config.dart';

void main() {
  test('convenience fee matches the server, rounded up to the next paisa', () {
    expect(AppConfig.convenienceFeePaise(1), 3);
    expect(AppConfig.convenienceFeePaise(500), 1180);
    expect(AppConfig.convenienceFeePaise(0), 0);
  });
}
