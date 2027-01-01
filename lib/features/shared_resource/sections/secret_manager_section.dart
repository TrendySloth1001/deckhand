import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/json.dart';
import '../../../core/auth/app_lock.dart';
import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/envs.dart';
import '../data/integration_tokens.dart';
import '../data/secret_manager.dart';
import '../resource_ref.dart';
import '../widgets/common.dart';
import '../widgets/secret_keys_sheet.dart';

/// The secret manager a resource reads `{{vault.NAME}}` variables from at each deployment.
class SecretManagerSection extends ConsumerWidget {
  const SecretManagerSection(this.resource, {super.key});
  final ResourceRef resource;

  Future<void> _link(BuildContext context, WidgetRef ref, SecretSource source) async {
    final repository = ref.read(secretManagerProvider);
    bool isKind(Map<String, Object?> v, TokenProvider p) =>
        source.tokens.where((t) => t.uuid == v['token']).firstOrNull?.provider == p;
    FieldSpec field(TokenProvider p, String key, String label, {bool required = false, String? hint, String? help}) =>
        FieldSpec('settings.$key', label, required: required, hint: hint, help: help, visibleWhen: (v) => isKind(v, p));
    const onlyAccount = 'Only for a service account token. A service token already has it.';
    final ok = await showFormSheet(
      context,
      title: source.linked ? 'Edit secret manager' : 'Connect a secret manager',
      saveLabel: source.linked ? 'Save' : 'Connect',
      changesOnly: false,
      initial: {
        'token': source.tokenUuid ?? source.tokens.firstOrNull?.uuid,
        for (final e in source.settings.entries) 'settings.${e.key}': e.value,
      },
      fields: [
        FieldSpec(
          'token',
          'Integration token',
          kind: FieldKind.select,
          required: true,
          options: [for (final t in source.tokens) Option(t.uuid, t.name, help: t.provider?.label)],
        ),
        field(TokenProvider.doppler, 'project', 'Project', help: onlyAccount),
        field(TokenProvider.doppler, 'config', 'Config', hint: 'prd', help: onlyAccount),
        field(TokenProvider.infisical, 'project_id', 'Project ID', required: true),
        field(TokenProvider.infisical, 'environment', 'Environment slug', required: true, hint: 'prod'),
        field(TokenProvider.infisical, 'secret_path', 'Secret path', hint: '/'),
        field(TokenProvider.vault, 'mount', 'KV v2 mount', required: true, hint: 'secret'),
        field(TokenProvider.vault, 'path', 'Secret path', required: true, hint: 'my-app/production'),
      ],
      onSave: (v) => repository.link(resource, '${v['token']}', {
        for (final e in v.entries)
          if (e.key.startsWith('settings.') && e.value != null) e.key.substring(9): e.value,
      }),
    );
    if (!ok || !context.mounted) return;
    ref.invalidate(secretSourceProvider(resource));
    toast(context, 'Saved. It is used at the next deployment.', tone: Tone.success);
  }

  Future<void> _unlink(BuildContext context, WidgetRef ref) async {
    final repository = ref.read(secretManagerProvider);
    final lock = ref.read(appLockProvider.notifier);
    final ok = await confirmAction(
      context,
      title: 'Remove the secret manager?',
      text: 'Variables that start with {{vault. make the next deployment fail until you remove them too.',
      button: 'Remove',
      danger: true,
    );
    if (ok == null || !await lock.confirm('Remove the secret manager') || !context.mounted) return;
    await runAction(context, () => repository.unlink(resource), done: 'Removed');
    if (context.mounted) ref.invalidate(secretSourceProvider(resource));
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final repository = ref.read(secretManagerProvider);
    final ok = await confirmAction(
      context,
      title: 'Import all keys?',
      text: 'Adds a variable for every key that has none yet. The values stay in the secret manager.',
      button: 'Import',
    );
    if (ok == null || !context.mounted) return;
    var added = 0;
    if (!await runAction(context, () async => added = await repository.importAll(resource)) || !context.mounted) return;
    ref.invalidate(envsProvider(EnvScope.resource(resource)));
    toast(
      context,
      added == 0 ? 'Every key already has a variable.' : '${count(added, 'variable')} added',
      tone: Tone.success,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(secretSourceProvider(resource));
    final source = value.value;
    return AppSection(
      title: 'Secret manager',
      subtitle: 'Values are read at each deployment and never stored in Coolify.',
      padded: false,
      actions: [
        if (source != null && source.linked && source.tokens.isNotEmpty)
          AppButton('Edit', icon: LucideIcons.pencil, onPressed: () => _link(context, ref, source)),
      ],
      child: AsyncView(
        value: value,
        loading: const SkeletonList(rows: 2),
        onRetry: () => ref.invalidate(secretSourceProvider(resource)),
        data: (s) => s.linked ? _linked(context, ref, s) : _none(context, ref, s),
      ),
    );
  }

  Widget _none(BuildContext context, WidgetRef ref, SecretSource s) => s.tokens.isEmpty
      ? EmptyState(
          icon: LucideIcons.keyRound,
          title: 'No secret manager tokens',
          text: 'Add a Doppler, Infisical or HashiCorp Vault token first.',
          action: AppButton('Integration tokens', onPressed: () => context.push(Routes.settings('integration-tokens'))),
        )
      : EmptyState(
          icon: LucideIcons.keyRound,
          title: 'Not connected',
          text: 'Connect one to use its secrets as variables.',
          action: AppButton('Connect', onPressed: () => _link(context, ref, s)),
        );

  Widget _linked(BuildContext context, WidgetRef ref, SecretSource s) => AppRows(
    children: [
      DetailRow('Integration token', s.token?.name ?? 'Not visible to this token'),
      DetailRow('Provider', s.provider?.label),
      for (final e in s.settings.entries)
        if (s.settings.str(e.key) case final text?) DetailRow(_label(e.key), text),
      ButtonWrap([
        AppButton('Browse keys', onPressed: () => showSecretKeys(context, ref, resource)),
        AppButton('Import all keys', onPressed: () => _import(context, ref)),
        AppButton('Remove', kind: ButtonKind.danger, onPressed: () => _unlink(context, ref)),
      ]),
    ],
  );

  String _label(String key) => switch (key) {
    'project' => 'Project',
    'config' => 'Config',
    'project_id' => 'Project ID',
    'environment' => 'Environment slug',
    'secret_path' || 'path' => 'Secret path',
    'mount' => 'KV v2 mount',
    _ => key,
  };
}
