import 'api.dart';

/// Checks [data] against Laravel-style rules (`required|string|max:255`) and throws the
/// 422 that Coolify answers. Fields outside [allowed] are refused, as most endpoints do.
///
/// [plainMessages] uses Laravel's own text for a missing field instead of the one of
/// Coolify's `customApiValidator()`.
void validate(
  Map<String, Object?> data,
  Map<String, String> rules, {
  Iterable<String>? allowed,
  bool plainMessages = false,
}) {
  final errors = <String, List<String>>{};
  rules.forEach((field, rule) {
    final messages = _check(field, data, rule.split('|'), plainMessages);
    if (messages.isNotEmpty) errors[field] = messages;
  });
  if (allowed != null) {
    final known = allowed.toSet();
    for (final field in data.keys) {
      if (!known.contains(field)) {
        (errors[field] ??= []).add('This field is not allowed.');
      }
    }
  }
  if (errors.isNotEmpty) throw ApiError.invalid(errors);
}

List<String> _check(String field, Map<String, Object?> data, List<String> rules, bool plain) {
  final label = field.replaceAll('_', ' ');
  final value = data[field];
  final blank = value == null || value is String && value.trim().isEmpty || value is Iterable && value.isEmpty;
  final required = rules.any((rule) {
    if (rule == 'required') return true;
    if (rule.startsWith('required_without:')) {
      return rule.substring(17).split(',').every((other) => data[other] == null || data[other] == '');
    }
    return false;
  });
  if (blank) {
    if (required) {
      return [plain ? 'The $label field is required.' : 'This field is required.'];
    }
    if (value == null) {
      // Laravel refuses an explicit null unless the field is nullable.
      if (data.containsKey(field) &&
          !rules.contains('nullable') &&
          rules.any(const {'string', 'boolean', 'integer', 'array'}.contains)) {
        return [_typeMessage(label, rules)];
      }
      return const [];
    }
  }
  final numeric = rules.contains('integer') || rules.contains('numeric');
  final messages = <String>[];
  for (final rule in rules) {
    final colon = rule.indexOf(':');
    final name = colon < 0 ? rule : rule.substring(0, colon);
    final arg = colon < 0 ? '' : rule.substring(colon + 1);
    final size = switch (value) {
      final num number when numeric => number,
      final String text when numeric => num.tryParse(text) ?? 0,
      final String text => text.length,
      final Iterable<Object?> list => list.length,
      _ => 0,
    };
    final unit = value is String && !numeric ? ' characters' : '';
    final message = switch (name) {
      'string' when value is! String => 'The $label field must be a string.',
      'boolean' when !(value is bool || const {0, 1, '0', '1'}.contains(value)) =>
        'The $label field must be true or false.',
      'integer' when int.tryParse('$value') == null => 'The $label field must be an integer.',
      'numeric' when num.tryParse('$value') == null => 'The $label field must be a number.',
      'array' when value is! List && value is! Map => 'The $label field must be an array.',
      'min' when size < num.parse(arg) => 'The $label field must be at least $arg$unit.',
      'max' when size > num.parse(arg) => 'The $label field must not be greater than $arg$unit.',
      'in' when !arg.split(',').contains('$value') => 'The selected $label is invalid.',
      'url' when !_isUrl('$value') => 'The $label field must be a valid URL.',
      'email' when !RegExp(r'^\S+@\S+\.\S+$').hasMatch('$value') => 'The $label field must be a valid email address.',
      'missing' => 'The $label field must be missing.',
      'name' when !RegExp(r'''^[\p{L}\p{M}\p{N}\s\-_.@/&()#,:+|'"]+$''', unicode: true).hasMatch('$value') =>
        'The name may only contain letters (including Unicode), numbers, spaces, '
            'and these characters: - _ . / : ( )',
      'env_key' when !RegExp(r'^[A-Za-z_][A-Za-z0-9_.-]*$').hasMatch('$value') =>
        'The $label may only contain letters, numbers, underscores, dots, and dashes, '
            'and must not start with a number.',
      'cron' when !isCron('$value') => 'Invalid cron expression or frequency format.',
      _ => null,
    };
    if (message != null) messages.add(message);
  }
  return messages;
}

String _typeMessage(String label, List<String> rules) => switch (rules) {
  _ when rules.contains('boolean') => 'The $label field must be true or false.',
  _ when rules.contains('integer') => 'The $label field must be an integer.',
  _ when rules.contains('array') => 'The $label field must be an array.',
  _ => 'The $label field must be a string.',
};

bool _isUrl(String value) {
  final uri = Uri.tryParse(value);
  return uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty;
}

/// Coolify takes cron expressions and a few words.
bool isCron(String value) {
  const words = {
    'every_minute',
    'hourly',
    'daily',
    'weekly',
    'monthly',
    'yearly',
    '@hourly',
    '@daily',
    '@weekly',
    '@monthly',
    '@yearly',
  };
  if (words.contains(value)) return true;
  final parts = value.trim().split(RegExp(r'\s+'));
  return parts.length == 5 && parts.every((part) => RegExp(r'^[\d*/,\-A-Za-z]+$').hasMatch(part));
}

/// Splits rules that many fields share.
Map<String, String> each(Iterable<String> fields, String rule) => {for (final field in fields) field: rule};
