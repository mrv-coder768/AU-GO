/// Polls returning the same fix must never extend its original lifetime.
Duration? remainingLifetime(DateTime? fix, DateTime now, DateTime? previous) {
  if (fix == null || (previous != null && fix.isBefore(previous))) return null;
  final age = now.difference(fix);
  if (age < const Duration(seconds: -5) || age >= const Duration(minutes: 1)) {
    return null;
  }
  return const Duration(minutes: 1) - age;
}
