import 'package:busmate_app/tracking/tracking_labels.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('demo labels disclose simulated GPS and direct distance', () {
    const labels = TrackingLabels(demo: true);
    expect(labels.subtitle, contains('SIMULATION'));
    expect(labels.distance(1.23), '1.2 km straight-line distance');
    expect(labels.etaNote, contains('30 km/h'));
    for (final active in [true, false]) {
      expect(labels.gpsBadge(active), 'SIMULATED GPS');
      expect(labels.status(active).toLowerCase(), isNot(contains('live')));
    }
  });

  test('live tracking distinguishes waiting from active GPS', () {
    const labels = TrackingLabels(demo: false);
    expect(labels.gpsBadge(false), 'WAITING FOR GPS');
    expect(labels.gpsBadge(true), 'LIVE GPS');
    expect(labels.status(false), contains('Waiting'));
    expect(labels.distance(1.23), '1.2 km by road');
    expect(labels.etaNote, contains('fallback'));
  });
}
