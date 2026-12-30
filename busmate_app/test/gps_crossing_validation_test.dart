import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:busmate_app/tracking/geometry.dart';

void main() {
  group('GPS input validation', () {
    test('non-finite values are rejected', () {
      expect(toDouble(double.nan), isNull);
      expect(toDouble('Infinity'), isNull);
      expect(toDouble('-Infinity'), isNull);
      expect(toDouble('17.43'), 17.43);
    });

    test('invalid stop coordinates are rejected', () {
      expect(stopPosition({'latitude': 'NaN', 'longitude': 78}), isNull);
      expect(stopPosition({'latitude': 91, 'longitude': 78}), isNull);
      expect(stopPosition({'latitude': 17, 'longitude': 181}), isNull);
    });

    test('antipodal distance is finite', () {
      expect(
        calculateDistanceKm(const LatLng(0, 0), const LatLng(0, 180)),
        closeTo(20015.1, 1),
      );
    });
  });

  group('GPS crossing evidence', () {
    const start = LatLng(0, 0);
    const end = LatLng(0, 0.004);
    const stop = LatLng(0, 0.002);

    test('recent plausible path detects intermediate stop', () {
      expect(
        hasReachedStop(
          stop, end, previous: start,
          elapsed: const Duration(seconds: 20),
        ),
        isTrue,
      );
    });

    test('long GPS gap cannot cross an intermediate stop', () {
      expect(
        hasReachedStop(
          stop, end, previous: start,
          elapsed: const Duration(minutes: 2),
        ),
        isFalse,
      );
    });

    test('implausible GPS jump cannot cross an intermediate stop', () {
      expect(
        hasReachedStop(
          stop, end, previous: start,
          elapsed: const Duration(seconds: 5),
        ),
        isFalse,
      );
    });

    test('duplicate and backwards timestamps reject segment evidence', () {
      expect(canUseGpsSegment(start, end, Duration.zero), isFalse);
      expect(
        canUseGpsSegment(start, end, const Duration(seconds: -1)),
        isFalse,
      );
    });

    test('stationary GPS jitter does not infer a path', () {
      expect(
        canUseGpsSegment(start, const LatLng(0, 0.00001),
            const Duration(seconds: 5)),
        isFalse,
      );
    });

    test('direct proximity works without previous GPS', () {
      expect(hasReachedStop(stop, stop), isTrue);
    });

    test('distant stop without previous GPS is not crossed', () {
      expect(hasReachedStop(stop, end), isFalse);
    });
  });
}
