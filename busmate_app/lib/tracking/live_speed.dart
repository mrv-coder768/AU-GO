import 'dart:math' as math;
import 'package:latlong2/latlong.dart';
import 'geometry.dart';

/// A speed from a single cached location is not evidence of motion.
class LiveSpeed {
  static const lifetime = Duration(seconds: 10);
  LatLng? _point;
  DateTime? _at;
  double _kmh = 0;
  bool confirmed = false;

  void reset() {
    _point = null;
    _at = null;
    _kmh = 0;
    confirmed = false;
  }

  Duration remaining(DateTime now) {
    final at = _at;
    if (at == null) return Duration.zero;
    final age = now.difference(at);
    if (age >= lifetime) return Duration.zero;
    return age.isNegative ? lifetime : lifetime - age;
  }

  double update(LatLng point, DateTime at, DateTime now, double? mps,
      {double? accuracy}) {
    final last = _at;
    final previous = _point;
    final age = now.difference(at);
    if (age >= lifetime || age < const Duration(seconds: -5) ||
        (last != null && at.isBefore(last))) {
      reset();
      return 0;
    }
    if (last != null && at.isAtSameMomentAs(last)) return _kmh;
    _at = at;
    _point = point;
    _kmh = 0;
    confirmed = false;
    if (last == null || previous == null) return 0;
    final elapsed = at.difference(last);
    if (elapsed > const Duration(seconds: 15) ||
        elapsed < const Duration(seconds: 1)) {
      return 0;
    }

    final metres = calculateDistanceKm(previous, point) * 1000;
    final seconds = elapsed.inMilliseconds / 1000;
    final measured = metres / seconds;
    final jitter = accuracy != null && accuracy.isFinite
        ? accuracy.clamp(6.0, 25.0).toDouble() : 6.0;
    if (!measured.isFinite || measured > 120 / 3.6) return 0;
    confirmed = true;
    if (metres <= jitter || measured <= 3 / 3.6) return 0;
    if (mps == null || !mps.isFinite || mps < 0 || mps > 120 / 3.6) {
      confirmed = false;
      return 0;
    }
    if (mps <= 3 / 3.6) return 0;
    // A large reported spike must also be supported by actual displacement.
    _kmh = math.min(mps, measured * 1.25) * 3.6;
    return _kmh;
  }
}
