import 'dart:math';

import 'package:latlong2/latlong.dart';

double? toDouble(dynamic value) {
  if (value == null) return null;
  final parsed = double.tryParse(value.toString());
  return parsed != null && parsed.isFinite ? parsed : null;
}

double calculateDistanceKm(LatLng start, LatLng end) {
  const earthRadiusKm = 6371.0;

  final lat1 = start.latitude * pi / 180;
  final lat2 = end.latitude * pi / 180;

  final deltaLat = (end.latitude - start.latitude) * pi / 180;
  final deltaLng = (end.longitude - start.longitude) * pi / 180;

  final a =
      pow(sin(deltaLat / 2), 2) +
      cos(lat1) * cos(lat2) * pow(sin(deltaLng / 2), 2);

  final bounded = a.clamp(0.0, 1.0).toDouble();
  return earthRadiusKm * 2 * atan2(sqrt(bounded), sqrt(1 - bounded));
}

double distancePointToGpsSegmentMeters(LatLng point, LatLng start, LatLng end) {
  final meanLatitude =
      (start.latitude + end.latitude + point.latitude) / 3 * pi / 180;

  final metersPerLongitudeDegree = 111320.0 * cos(meanLatitude);
  const metersPerLatitudeDegree = 110540.0;

  double x(double longitude) => longitude * metersPerLongitudeDegree;
  double y(double latitude) => latitude * metersPerLatitudeDegree;

  final px = x(point.longitude);
  final py = y(point.latitude);

  final ax = x(start.longitude);
  final ay = y(start.latitude);

  final bx = x(end.longitude);
  final by = y(end.latitude);

  final dx = bx - ax;
  final dy = by - ay;

  final lengthSquared = dx * dx + dy * dy;

  if (lengthSquared == 0) {
    return sqrt(pow(px - ax, 2) + pow(py - ay, 2));
  }

  final projection = ((px - ax) * dx + (py - ay) * dy) / lengthSquared;

  final t = projection.clamp(0.0, 1.0);

  final closestX = ax + t * dx;
  final closestY = ay + t * dy;

  return sqrt(pow(px - closestX, 2) + pow(py - closestY, 2));
}

LatLng? stopPosition(Map<String, dynamic> stop) {
  final lat = toDouble(stop['latitude']);
  final lng = toDouble(stop['longitude']);

  if (lat == null || lng == null) return null;

  if (lat < -90 || lat > 90 || lng < -180 || lng > 180) {
    return null;
  }

  return LatLng(lat, lng);
}

/// A straight GPS segment is only meaningful between recent, plausible fixes.
/// Do not infer a bus crossed intermediate stops during a long outage or jump.
bool canUseGpsSegment(
  LatLng previous,
  LatLng current,
  Duration elapsed,
) {
  if (elapsed <= Duration.zero || elapsed > const Duration(seconds: 30)) {
    return false;
  }

  final metres = calculateDistanceKm(previous, current) * 1000;
  final seconds = elapsed.inMilliseconds / 1000;
  if (!metres.isFinite || metres < 5) return false;

  // Conservative upper bound for road travel; not a speed estimate.
  return metres / seconds <= 120 / 3.6;
}

/// Retains the existing pickup-radius behavior; segment evidence is optional.
bool hasReachedStop(
  LatLng stop,
  LatLng current, {
  LatLng? previous,
  Duration? elapsed,
  double currentRadiusMeters = 150,
  double segmentRadiusMeters = 200,
}) {
  if (calculateDistanceKm(current, stop) * 1000 <= currentRadiusMeters) {
    return true;
  }
  if (previous == null ||
      elapsed == null ||
      !canUseGpsSegment(previous, current, elapsed)) {
    return false;
  }
  return distancePointToGpsSegmentMeters(stop, previous, current) <=
      segmentRadiusMeters;
}
