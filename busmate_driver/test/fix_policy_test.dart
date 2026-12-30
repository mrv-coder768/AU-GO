import 'package:busmate_driver/fix_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 30, 20);
  DateTime at(int s) => now.add(Duration(seconds: s));

  test('Reject cached fixes at 30 seconds', () {
    expect(FixPolicy().accept(at(-30), now), isFalse);
    expect(FixPolicy().accept(at(-29), now), isTrue);
  });
  test('Clock skew has a five-second limit', () {
    expect(FixPolicy().accept(at(6), now), isFalse);
    expect(FixPolicy().accept(at(5), now), isTrue);
  });
  test('Duplicate and reversed fixes cannot refresh a trip', () {
    final policy = FixPolicy();
    expect(policy.accept(now, now), isTrue);
    expect(policy.accept(now, at(1)), isFalse);
    expect(policy.accept(at(-1), at(2)), isFalse);
    expect(policy.accept(at(3), at(3)), isTrue);
  });
  test('Bound writes to one attempt per five seconds', () {
    final policy = FixPolicy();
    expect(policy.startUpload(now), isTrue);
    expect(policy.startUpload(at(4)), isFalse);
    expect(policy.startUpload(at(5)), isTrue);
  });
}
