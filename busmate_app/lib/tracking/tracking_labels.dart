/// Keeps the simulated route distinct from device GPS in every tracking panel.
class TrackingLabels {
  const TrackingLabels({required this.demo});

  final bool demo;

  String get subtitle =>
      demo ? 'AU GO - SIMULATION' : 'AU GO - LIVE TRACKING';

  String gpsBadge(bool active) {
    if (demo) return 'SIMULATED GPS';
    return active ? 'LIVE GPS' : 'WAITING FOR GPS';
  }

  String status(bool active) {
    if (demo) return active ? 'Simulated trip in progress' : 'Preparing demo';
    return active
        ? 'Live tracking is active'
        : 'Waiting for an active bus location';
  }

  String distance(double km) {
    final value = km.toStringAsFixed(1);
    return demo ? '$value km straight-line distance' : '$value km by road';
  }

  String get etaNote => demo
      ? 'Demo ETA uses straight-line distance and a simulated speed of 30 km/h.'
      : 'ETA uses road distance and bus speed, with a fallback speed when needed. '
          'Live traffic is not included.';
}
