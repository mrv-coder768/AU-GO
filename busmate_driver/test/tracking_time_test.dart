import 'package:flutter_test/flutter_test.dart';
import 'package:busmate_driver/main.dart';

void main() {
  group('Morning GPS cutoff', () {
    test('Allows tracking before 10 AM', () {
      expect(isTrackingClosed(DateTime(2026, 12, 30, 9, 59, 59)), isFalse);
    });

    test('Blocks tracking exactly at 10 AM', () {
      expect(isTrackingClosed(DateTime(2026, 12, 30, 10, 0)), isTrue);
    });

    test('Blocks afternoon tracking', () {
      expect(isTrackingClosed(DateTime(2026, 12, 30, 14, 0)), isTrue);
    });

    test('Blocks evening tracking', () {
      expect(isTrackingClosed(DateTime(2026, 12, 30, 23, 59)), isTrue);
    });
  });
}
