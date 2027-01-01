import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/auth/app_lock.dart';
import '../../../ui/ui.dart';
import '../data/envs.dart';

// A value is one box or several lines, so it has two fields that are saved as one.
const _lines = 'value_lines';
bool _isMultiline(Map<String, Object?> v) => v['is_multiline'] == true;
bool _isSingle(Map<String, Object?> v) => !_isMultiline(v);

List<FieldSpec> _fields(EnvScope scope, {EnvVar? env}) {
  final help = env != null && env.valueHidden
      ? '${env.locked ? "The locked value can't be shown." : "This token can't read the value."} Leave this empty to keep it.'
      : scope.shared
      ? null
      : 'Shared variables are written as {{team.NAME}}, {{project.NAME}}, {{environment.NAME}} or {{server.NAME}}.';
  return [
    if (env == null || scope.shared)
      const FieldSpec('key', 'Name', required: true, hint: 'API_URL', validate: checkEnvKey),
    FieldSpec('value', 'Value', kind: FieldKind.secret, help: help, visibleWhen: _isSingle),
    FieldSpec(_lines, 'Value', kind: FieldKind.code, help: help, visibleWhen: _isMultiline),
    FieldSpec('comment', 'Comment', hint: 'Optional note', validate: _checkComment),
    const FieldSpec('is_multiline', 'Multiline', kind: FieldKind.toggle, help: 'The value has more than one line.'),
    const FieldSpec(
      'is_literal',
      'Literal',
      kind: FieldKind.toggle,
      help: r'Keeps $NAME in the value as it is, instead of filling in another variable.',
    ),
    if (scope.application) ...const [
      FieldSpec(
        'is_buildtime',
        'Build time',
        kind: FieldKind.toggle,
        help: 'Available while the image is built. A change needs a new build.',
      ),
      FieldSpec('is_runtime', 'Runtime', kind: FieldKind.toggle, help: 'Available in the running container.'),
    ],
    if (env == null)
      const FieldSpec(
        'is_shown_once',
        'Lock',
        kind: FieldKind.toggle,
        help: 'The value can never be shown again, only replaced.',
      ),
  ];
}

String? _checkComment(Object? v) => '${v ?? ''}'.length > 256 ? 'Use 256 characters or fewer.' : null;

Json _merged(Map<String, Object?> v) {
  final out = {...v};
  if (out.containsKey(_lines)) out['value'] = out.remove(_lines);
  return out;
}

Future<bool> addEnv(
  BuildContext context,
  WidgetRef ref,
  EnvScope scope, {
  bool preview = false,
  String? key,
  String? value,
}) async {
  final repository = ref.read(envRepositoryProvider);
  final ok = await showFormSheet(
    context,
    title: 'New variable',
    subtitle: preview ? 'For preview deployments' : null,
    saveLabel: 'Add',
    changesOnly: false,
    initial: {'key': key, 'value': value, 'is_buildtime': true, 'is_runtime': true},
    fields: _fields(scope),
    onSave: (v) => repository.create(scope, {..._merged(v), if (scope.application) 'is_preview': preview}),
  );
  if (ok && context.mounted) {
    ref.invalidate(envsProvider(scope));
    toast(context, 'Variable added', tone: Tone.success);
  }
  return ok;
}

/// The form holds the value, so it opens only for the phone's owner.
Future<void> editEnv(BuildContext context, WidgetRef ref, EnvScope scope, EnvVar env) async {
  final repository = ref.read(envRepositoryProvider);
  if (!env.valueHidden && !await ref.read(appLockProvider.notifier).confirm('Edit ${env.key}')) return;
  if (!context.mounted) return;
  final ok = await showFormSheet(
    context,
    title: 'Edit variable',
    subtitle: env.key,
    fields: _fields(scope, env: env),
    initial: {
      'key': env.key,
      'value': env.value,
      _lines: env.value,
      'comment': env.comment,
      'is_multiline': env.multiline,
      'is_literal': env.literal,
      'is_buildtime': env.buildtime,
      'is_runtime': env.runtime,
    },
    onSave: (v) => repository.update(scope, env, _merged(v)),
  );
  if (!ok || !context.mounted) return;
  ref.invalidate(envsProvider(scope));
  toast(context, scope.shared ? 'Saved' : 'Saved. Redeploy to use it.', tone: Tone.success);
}

Future<void> lockEnv(BuildContext context, WidgetRef ref, EnvScope scope, EnvVar env) async {
  final repository = ref.read(envRepositoryProvider);
  final ok = await confirmAction(
    context,
    title: 'Lock ${env.key}?',
    text:
        'The value can never be shown again, here or on the website. You can still replace it or delete the variable.',
    button: 'Lock',
    danger: true,
  );
  if (ok == null || !context.mounted) return;
  await runAction(context, () => repository.update(scope, env, {'is_shown_once': true}), done: 'Locked');
  if (context.mounted) ref.invalidate(envsProvider(scope));
}

Future<void> deleteEnv(BuildContext context, WidgetRef ref, EnvScope scope, EnvVar env) async {
  final repository = ref.read(envRepositoryProvider);
  final lock = ref.read(appLockProvider.notifier);
  final ok = await confirmAction(
    context,
    title: 'Delete ${env.key}?',
    text: scope.shared
        ? 'Resources that refer to it lose this value at their next deployment.'
        : 'It is gone at the next deployment. This cannot be undone.',
    button: 'Delete',
    danger: true,
    typeToConfirm: env.key,
  );
  if (ok == null || !await lock.confirm('Delete ${env.key}') || !context.mounted) return;
  await runAction(context, () => repository.delete(scope, env), done: 'Deleted');
  if (context.mounted) ref.invalidate(envsProvider(scope));
}
