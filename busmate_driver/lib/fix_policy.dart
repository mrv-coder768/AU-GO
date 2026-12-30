/// Only fresh, ordered fixes from the current session are eligible.
class FixPolicy {
  DateTime? _last;
  DateTime? _attempt;

  bool accept(DateTime fix, DateTime now) {
    final age = now.difference(fix);
    if (age >= const Duration(seconds: 30) ||
        age < const Duration(seconds: -5) ||
        (_last != null && !fix.isAfter(_last!))) {
      return false;
    }
    _last = fix;
    return true;
  }

  bool startUpload(DateTime now) {
    final last = _attempt;
    if (last != null && !now.isBefore(last) &&
        now.difference(last) < const Duration(seconds: 5)) {
      return false;
    }
    _attempt = now;
    return true;
  }
}
