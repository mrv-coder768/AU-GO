import 'package:flutter_test/flutter_test.dart';
import 'package:busmate_driver/main.dart';

void main() {
  group('GPS validation', () {
    test('Accepts valid Hyderabad coordinates', () {
      expect(isValidGpsReading(17.385, 78.4867, 10), isTrue);
    });

    test('Rejects invalid latitude', () {
      expect(isValidGpsReading(91, 78.4867, 10), isFalse);
    });

    test('Rejects invalid longitude', () {
      expect(isValidGpsReading(17.385, 181, 10), isFalse);
    });

    test('Rejects negative invalid latitude', () {
      expect(isValidGpsReading(-91, 78.4867, 10), isFalse);
    });

    test('Rejects NaN coordinates', () {
      expect(isValidGpsReading(double.nan, 78.4867, 10), isFalse);
    });

    test('Rejects infinite coordinates', () {
      expect(isValidGpsReading(17.385, double.infinity, 10), isFalse);
    });

    test('Rejects negative accuracy', () {
      expect(isValidGpsReading(17.385, 78.4867, -1), isFalse);
    });

    test('Rejects poor GPS accuracy', () {
      expect(isValidGpsReading(17.385, 78.4867, 101), isFalse);
    });

    test('Accepts accuracy boundary of 100 metres', () {
      expect(isValidGpsReading(17.385, 78.4867, 100), isTrue);
    });

    test('Rejects invalid accuracy values', () {
      expect(isValidGpsReading(17.385, 78.4867, double.nan), isFalse);
    });
  });
}
