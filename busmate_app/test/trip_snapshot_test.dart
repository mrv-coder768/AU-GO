import 'package:busmate_app/tracking/trip_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const fix = {'latitude': 17.4, 'longitude': 78.5};
  test('One-to-one trip response', () => expect(tripFix(fix), fix));
  test('Single embedded row', () => expect(tripFix([fix]), fix));
  test('No location yet', () {
    expect(tripFix(null), isNull);
    expect(tripFix([]), isNull);
  });
  test('Reject ambiguous or corrupt GPS rows', () {
    expect(tripFix([fix, fix]), isNull);
    expect(tripFix('invalid'), isNull);
  });
}
