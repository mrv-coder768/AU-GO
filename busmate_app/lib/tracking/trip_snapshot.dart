/// PostgREST may embed a single row or a list depending on its schema cache.
/// A trip has one current position. Reject ambiguous or malformed payloads.
Map<String, dynamic>? tripFix(Object? embedded) {
  final row = embedded is List
      ? (embedded.length == 1 ? embedded.single : null)
      : embedded;
  return row is Map<String, dynamic> ? row : null;
}
