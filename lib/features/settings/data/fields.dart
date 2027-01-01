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

/// Refuses to save when [keys] would be empty. One the token can't read may well be set, so it passes.
void requireFilled(Json saved, Map<String, Object?> changes, Map<String, String> keys) {
  final after = {...saved, ...changes};
  final problems = {
    for (final MapEntry(:key, value: label) in keys.entries)
      if (after.containsKey(key) && after.str(key) == null) key: '$label is needed.',
  };
  if (problems.isNotEmpty) {
    throw ApiException(ApiErrorKind.validation, 'Check the fields marked in red.', fieldErrors: problems);
  }
}
