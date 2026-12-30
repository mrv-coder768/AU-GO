import 'package:busmate_app/tracking/campus_path.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  const stops = [LatLng(0, 0), LatLng(0, 0.01), LatLng(0, 0.02)];
  late CampusPath path;
  setUp(() => path = CampusPath(stops, stops));

  test('Route begins at first pickup and ends at campus without GPS', () {
    expect(path.remaining, stops);
    expect(path.passed, 0);
  });
  test('Joining after second stop only shows the inbound remainder', () {
    path.advance(const LatLng(0, 0.014), stops.last);
    expect(path.passed, 2);
    expect(path.remaining.first.longitude, closeTo(0.014, 0.00001));
    expect(path.remaining.last, stops.last);
  });
  test('Moving backwards does not send the route back to a pickup', () {
    path.advance(const LatLng(0, 0.012), stops.last);
    final before = path.metres;
    path.advance(stops.first, stops.last);
    expect(path.metres, before);
    expect(path.passed, 2);
  });
  test('Ignore distant or implausible fixes', () {
    path.advance(stops.first, stops.last);
    expect(path.advance(const LatLng(1, 0.01), stops.last), isFalse);
    expect(path.advance(stops.last, stops.last, elapsed: const Duration(seconds: 5)), isFalse);
    expect(path.arrived, isFalse);
  });
  test('Campus completes the route and a new trip starts cleanly', () {
    path.advance(stops.last, stops.last);
    expect(path.passed, 3);
    expect(path.remaining, isEmpty);
    path.reset();
    expect(path.remaining, stops);
    expect(path.passed, 0);
  });
  test('Reverse geometry is rejected', () {
    expect(() => CampusPath(stops.reversed.toList(), stops), throwsArgumentError);
  });
  test('A bend in the road keeps the direction of travel', () {
    final bent = CampusPath(const [LatLng(0, 0), LatLng(0.002, 0.004), LatLng(0, 0.01), LatLng(0, 0.02)], stops);
    bent.advance(const LatLng(0.001, 0.002), stops.last);
    expect(bent.remaining.last, stops.last);
  });
}
