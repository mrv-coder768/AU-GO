import 'package:busmate_app/tracking/live_fix.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t = DateTime.utc(2026, 12, 30, 12);
  DateTime offset(int seconds) => t.add(Duration(seconds: seconds));

  test('A fresh fix has one minute to live', () {
    expect(remainingLifetime(t, t, null), const Duration(minutes: 1));
  });
  test('Duplicate polls keep original expiry', () {
    expect(remainingLifetime(t, offset(55), t), const Duration(seconds: 5));
  });
  test('Reject at expiry and after', () {
    expect(remainingLifetime(t, offset(60), null), isNull);
    expect(remainingLifetime(t, offset(61), null), isNull);
  });
  test('Reject backwards timestamps', () {
    expect(remainingLifetime(offset(-2), t, offset(-1)), isNull);
  });
  test('Reject missing and implausibly future timestamps', () {
    expect(remainingLifetime(null, t, null), isNull);
    expect(remainingLifetime(offset(6), t, null), isNull);
  });
}
