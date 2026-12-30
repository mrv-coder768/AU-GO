/// Cancel pending writes when the trip changes, even if the same ID returns.
class TripGate {
  String? _id;
  int _revision = 0;

  String? get id => _id;
  int get revision => _revision;

  void setTrip(String? value) {
    final next = value == null || value.trim().isEmpty ? null : value.trim();
    if (_id == next) return;
    _id = next;
    _revision++;
  }

  bool matches(int snapshot) => _id != null && snapshot == _revision;
}
