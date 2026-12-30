import 'package:busmate_driver/trip_gate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('No sharing before a trip or with a blank ID', () {
    final gate = TripGate()..setTrip(' ');
    expect(gate.matches(gate.revision), isFalse);
  });

  test('Trip eligibility has no device clock cutoff', () {
    final gate = TripGate()..setTrip('18');
    expect(gate.matches(gate.revision), isTrue);
  });

  test('Repeated confirmations keep the current upload valid', () {
    final gate = TripGate()..setTrip('a');
    final pending = gate.revision;
    gate.setTrip('a');
    expect(gate.matches(pending), isTrue);
  });

  test('Finish and restart invalidate in-flight work', () {
    final gate = TripGate()..setTrip('a');
    final pending = gate.revision;
    gate.setTrip(null);
    expect(gate.matches(pending), isFalse);
    gate.setTrip('a');
    expect(gate.matches(pending), isFalse);
  });

  test('Switching trips invalidates the previous upload', () {
    final gate = TripGate()..setTrip('a');
    final pending = gate.revision;
    gate.setTrip('b');
    expect(gate.matches(pending), isFalse);
  });
}
