import 'dart:math' as math;
import 'package:latlong2/latlong.dart';
import 'geometry.dart';

/// Distances along one immutable, inbound polyline, in metres.
class CampusPath {
  CampusPath(List<LatLng> road, List<LatLng> stops)
      : points = List.unmodifiable(road) {
    if (road.length < 2 || stops.length < 2) throw ArgumentError('Route too short');
    for (int i = 1; i < road.length; i++) {
      along.add(along.last + 1000 * calculateDistanceKm(road[i - 1], road[i]));
    }
    if (along.last <= 0) throw ArgumentError('Empty route');
    for (final stop in stops) {
      final hit = _nearest(stop, stopMetres.isEmpty ? 0 : stopMetres.last);
      if (hit.gap > 220 || (stopMetres.isNotEmpty && hit.at <= stopMetres.last)) {
        throw ArgumentError('Stop order does not match road');
      }
      stopMetres.add(hit.at);
    }
    stopMetres[0] = 0;
    stopMetres.last = along.last;
  }

  final List<LatLng> points;
  final List<double> along = [0];
  final List<double> stopMetres = [];
  double metres = 0;
  bool matched = false;
  bool arrived = false;

  void reset() {
    metres = 0;
    matched = false;
    arrived = false;
  }

  ({double at, double gap}) _nearest(LatLng p, double from) {
    double at = 0;
    double gap = double.infinity;
    final scale = math.cos(p.latitude * math.pi / 180);
    for (int i = 1; i < points.length; i++) {
      if (along[i] < from || along[i] == along[i - 1]) continue;
      final a = points[i - 1];
      final b = points[i];
      final x = (p.longitude - a.longitude) * scale;
      final y = p.latitude - a.latitude;
      final dx = (b.longitude - a.longitude) * scale;
      final dy = b.latitude - a.latitude;
      final fraction = ((x * dx + y * dy) / (dx * dx + dy * dy)).clamp(0.0, 1.0);
      final distance = along[i - 1] + fraction * (along[i] - along[i - 1]);
      if (distance < from) continue;
      final ex = x - fraction * dx;
      final ey = y - fraction * dy;
      final error = math.sqrt(ex * ex + ey * ey) * 111320;
      if (error < gap) {
        gap = error;
        at = distance;
      }
    }
    return (at: at, gap: gap);
  }

  /// A detour or a backwards fix cannot rewind the line or advance stops.
  bool advance(LatLng gps, LatLng campus, {Duration? elapsed}) {
    if (arrived) return true;
    final hit = _nearest(gps, 0);
    if (hit.gap > 100) return false;
    if (matched && elapsed != null && elapsed.inSeconds <= 60 &&
        hit.at - metres > 100 + elapsed.inMilliseconds * 0.04) {
      return false;
    }
    matched = true;
    metres = math.max(metres, hit.at);
    if (along.last - hit.at <= 90 && calculateDistanceKm(gps, campus) <= 0.09) {
      metres = along.last;
      arrived = true;
    }
    return true;
  }

  int get passed {
    if (arrived) return stopMetres.length;
    if (!matched) return 0;
    return stopMetres.take(stopMetres.length - 1).where((m) => metres >= m + 25).length;
  }

  List<LatLng> get remaining {
    if (arrived) return const [];
    if (metres == 0) return points;
    final i = along.indexWhere((m) => m > metres);
    if (i < 1) return const [];
    final f = (metres - along[i - 1]) / (along[i] - along[i - 1]);
    final a = points[i - 1], b = points[i];
    return [
      LatLng(a.latitude + f * (b.latitude - a.latitude),
          a.longitude + f * (b.longitude - a.longitude)),
      ...points.skip(i),
    ];
  }
}
