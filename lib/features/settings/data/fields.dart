import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../ui/ui.dart';

/// A secret that Coolify leaves out of its answer when the token may not read it.
/// It can still be replaced, so an empty field then means "keep it".
FieldSpec secretField(
  Json json,
  String key,
  String label, {
  String? help,
  bool required = false,
  bool Function(Map<String, Object?>)? visibleWhen,
}) {
  final readable = json.containsKey(key);
  return FieldSpec(
    key,
    label,
    kind: FieldKind.secret,
    help: help,
    required: required && readable,
    hint: readable ? null : 'Leave empty to keep the saved one',
    emptyText: readable ? 'Not set' : 'Hidden from this token',
    visibleWhen: visibleWhen,
  );
}

/// Refuses to save when [keys] would be empty. One that the token can't read may well be set, so it passes,
/// unless this is [turningOn] what needs it: Coolify would save that without the secret, and nothing would be sent.
void requireFilled(Json saved, Map<String, Object?> changes, Map<String, String> keys, {required bool turningOn}) {
  final after = {...saved, ...changes};
  final problems = {
    for (final MapEntry(:key, value: label) in keys.entries)
      if (after.str(key) == null)
        if (after.containsKey(key))
          key: '$label is needed.'
        else if (turningOn)
          key: "$label is needed. Your token can't see whether one is saved.",
  };
  if (problems.isNotEmpty) {
    throw ApiException(ApiErrorKind.validation, 'Check the fields marked in red.', fieldErrors: problems);
  }
}
