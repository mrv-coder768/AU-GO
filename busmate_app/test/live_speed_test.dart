import 'package:busmate_app/tracking/live_speed.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  final base = DateTime.utc(2026, 12, 30);
  DateTime t(int s) => base.add(Duration(seconds: s));
  LatLng point(double m) => LatLng(m / 111195, 0);
  late LiveSpeed speed;
  setUp(() => speed = LiveSpeed());
  double fix(double metres, int seconds, [double? mps = 53 / 3.6]) =>
      speed.update(point(metres), t(seconds), t(seconds), mps);

  test('Opening a stationary bus with a stored 53 km/h shows zero', () {
    expect(fix(0, 0), 0);
    expect(speed.confirmed, isFalse);
    expect(fix(0, 5), 0);
    expect(speed.confirmed, isTrue);
  });
  test('First stationary fix clears a previously moving speed', () {
    fix(0, 0);
    expect(fix(74, 5), closeTo(53, 0.01));
    expect(fix(74, 10), 0);
  });
  test('Position drift stays zero even with a high sensor speed', () {
    fix(0, 0);
    expect(fix(4, 5), 0);
    expect(speed.update(point(17), t(10), t(10), 15, accuracy: 18), 0);
  });
  test('Zero sensor reading wins over displacement', () {
    fix(0, 0);
    expect(fix(74, 5, 0), 0);
  });
  test('Duplicate polls cannot keep an old speed alive', () {
    fix(0, 0);
    fix(74, 5);
    expect(speed.update(point(74), t(5), t(12), 15), closeTo(53, 0.01));
    expect(speed.remaining(t(12)), const Duration(seconds: 3));
    expect(speed.update(point(74), t(5), t(15), 15), 0);
  });
  test('Resume and trip changes require new motion evidence', () {
    fix(0, 0);
    fix(74, 5);
    speed.reset();
    expect(fix(150, 10), 0);
    expect(fix(450, 30), 0);
  });
  test('Bad timestamps and impossible jumps give zero', () {
    fix(0, 0);
    expect(fix(500, 5), 0);
    expect(fix(510, 4), 0);
    expect(speed.update(point(520), t(30), t(5), 15), 0);
  });
  test('Invalid speeds never create an ETA speed', () {
    fix(0, 0);
    expect(fix(70, 5, double.nan), 0);
    expect(fix(140, 10, null), 0);
    expect(fix(210, 15, -1), 0);
  });
}
