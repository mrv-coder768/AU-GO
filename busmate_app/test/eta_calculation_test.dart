import 'package:flutter_test/flutter_test.dart';
import 'package:busmate_app/main.dart';

void main() {
  group('AU GO ETA calculations', () {
    test('Normal bus speed', () {
      expect(calculateEtaMinutes(10, 30), 20);
    });

    test('Missing speed uses fallback', () {
      expect(calculateEtaMinutes(10, null), 30);
    });

    test('Stationary bus returns no ETA', () {
      expect(calculateEtaMinutes(5, 0), isNull);
    });

    test('Slow bus returns no ETA', () {
      expect(calculateEtaMinutes(5, 3), isNull);
    });

    test('Bus within arrival radius', () {
      expect(calculateEtaMinutes(0.05, 20), 0);
    });

    test('Outside arrival radius rounds up', () {
      expect(calculateEtaMinutes(0.06, 20), 1);
    });

    test('Missing road distance', () {
      expect(calculateEtaMinutes(null, 20), isNull);
    });

    test('Negative distance rejected', () {
      expect(calculateEtaMinutes(-5, 20), isNull);
    });

    test('Invalid distance rejected', () {
      expect(calculateEtaMinutes(double.nan, 20), isNull);
    });

    test('Infinite distance rejected', () {
      expect(calculateEtaMinutes(double.infinity, 20), isNull);
    });

    test('Negative speed rejected', () {
      expect(calculateEtaMinutes(5, -10), isNull);
    });

    test('Excessive speed uses fallback', () {
      expect(calculateEtaMinutes(10, 100), 30);
    });
  });
}
