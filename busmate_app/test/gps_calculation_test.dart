import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:busmate_app/main.dart';

void main() {
  group('GPS distance calculations', () {
    test('Same location returns zero distance', () {
      const point = LatLng(17.43, 78.65);
      expect(calculateDistanceKm(point, point), 0);
    });

    test('One degree latitude is approximately 111 km', () {
      expect(
        calculateDistanceKm(const LatLng(0, 0), const LatLng(1, 0)),
        closeTo(111.195, 0.1),
      );
    });

    test('Distance is symmetric', () {
      const a = LatLng(17.43, 78.65);
      const b = LatLng(17.45, 78.67);

      expect(
        calculateDistanceKm(a, b),
        closeTo(calculateDistanceKm(b, a), 0.000001),
      );
    });

    test('Different locations return positive distance', () {
      expect(
        calculateDistanceKm(
          const LatLng(17.43, 78.65),
          const LatLng(17.44, 78.66),
        ),
        greaterThan(0),
      );
    });

    test('Short GPS movement is approximately 111 metres', () {
      expect(
        calculateDistanceKm(
              const LatLng(17.43, 78.65),
              const LatLng(17.431, 78.65),
            ) *
            1000,
        closeTo(111.195, 1),
      );
    });

    test('Distance across equator is calculated correctly', () {
      expect(
        calculateDistanceKm(const LatLng(-0.5, 0), const LatLng(0.5, 0)),
        closeTo(111.195, 0.1),
      );
    });
  });

  group('GPS segment calculations', () {
    const start = LatLng(0, 0);
    const end = LatLng(0, 0.01);

    test('Stop directly on GPS path has zero distance', () {
      expect(
        distancePointToGpsSegmentMeters(const LatLng(0, 0.005), start, end),
        closeTo(0, 0.001),
      );
    });

    test('Stop near GPS path is within crossing radius', () {
      expect(
        distancePointToGpsSegmentMeters(const LatLng(0.001, 0.005), start, end),
        closeTo(110.54, 0.1),
      );
    });

    test('Distant stop is outside crossing radius', () {
      expect(
        distancePointToGpsSegmentMeters(const LatLng(0.003, 0.005), start, end),
        greaterThan(200),
      );
    });

    test('Stop beyond segment end uses nearest endpoint', () {
      expect(
        distancePointToGpsSegmentMeters(const LatLng(0, 0.02), start, end),
        closeTo(1113.2, 1),
      );
    });

    test('Stop before segment start uses nearest endpoint', () {
      expect(
        distancePointToGpsSegmentMeters(const LatLng(0, -0.01), start, end),
        closeTo(1113.2, 1),
      );
    });

    test('Stationary GPS segment avoids division by zero', () {
      expect(
        distancePointToGpsSegmentMeters(const LatLng(0.001, 0), start, start),
        closeTo(110.54, 0.1),
      );
    });
  });
}
