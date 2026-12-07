import 'package:flutter_test/flutter_test.dart';
import 'package:sportsone/utils/venue_text.dart';

void main() {
  test('a hall name is saved as Mumbai, India', () {
    expect(
      normalizeVenueName('Khar Gymkhana'),
      'Khar Gymkhana, Mumbai, India',
    );
    expect(qualifyVenueQuery('Khar Gymkhana'), 'Khar Gymkhana, Mumbai');
    expect(venueQueryPrefersMumbai('Khar Gymkhana'), isTrue);
  });

  test('Mumbai suburbs and other cities are kept', () {
    expect(
      normalizeVenueName('Andheri Sports Complex, Goregaon'),
      'Andheri Sports Complex, Goregaon, Mumbai, India',
    );
    expect(qualifyVenueQuery('Deccan Gymkhana, Pune'), 'Deccan Gymkhana, Pune');
    expect(venueQueryPrefersMumbai('Shree Shiv Chhatrapati, Pune'), isFalse);
  });

  test('places outside India are rejected', () {
    expect(isOutsideIndiaVenueText('Dubai Sports City'), isTrue);
    expect(isOutsideIndiaVenueText('Khar Gymkhana'), isFalse);
  });
}