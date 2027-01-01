typedef Json = Map<String, dynamic>;

/// Forgiving reads: Coolify sends some numbers as text, booleans as 0/1, and leaves out hidden fields.
extension JsonRead on Json {
  String? str(String k) {
    final v = this[k];
    if (v == null) return null;
    final s = v.toString();
    return s.isEmpty ? null : s;
  }

  int? integer(String k) {
    final v = this[k];
    return v is num ? v.toInt() : int.tryParse('${v ?? ''}');
  }

  double? decimal(String k) {
    final v = this[k];
    return v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
  }

  /// Null when the field is missing, so a hidden setting isn't shown as "off".
  bool? boolean(String k) => switch (this[k]) {
        final bool b => b,
        final num n => n != 0,
        'true' || '1' => true,
        'false' || '0' => false,
        _ => null,
      };

  DateTime? date(String k) {
    final s = str(k);
    if (s == null) return null;
    final d = DateTime.tryParse(s);
    if (d == null) return null;
    // Coolify leaves the zone off some UTC times.
    return (d.isUtc ? d : DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second)).toLocal();
  }

  Json? object(String k) => this[k] is Map ? Map<String, dynamic>.from(this[k] as Map) : null;
  List<Json> objects(String k) => jsonList(this[k]);
}

List<Json> jsonList(Object? v) {
  final list = switch (v) {
    final List l => l,
    {'data': final List l} => l,
    // PHP sends a list with gaps in it as an object with number keys.
    final Map m when m.isNotEmpty && m.keys.every((k) => int.tryParse('$k') != null) => m.values.toList(),
    _ => const [],
  };
  return [for (final e in list) if (e is Map) Map<String, dynamic>.from(e)];
}
