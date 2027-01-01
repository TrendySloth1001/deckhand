import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/auth/app_lock.dart';
import '../../../ui/ui.dart';
import '../data/database.dart';
import '../data/engine.dart';
import '../widgets/confirm.dart';
import '../widgets/database_fields.dart';

const _restartText = 'Saved. Restart the database to use it.';

class SettingsTab extends ConsumerWidget {
  const SettingsTab(this.db, {super.key});
  final Database db;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> save(Map<String, Object?> changes) async {
      await ref.read(databaseRepositoryProvider).update(db.uuid, changes);
      ref.invalidate(databaseProvider(db.uuid));
    }

    Widget section(String title, List<FieldSpec> fields, {String? subtitle, String savedText = _restartText}) =>
        EditableSection(
          title: title,
          subtitle: subtitle,
          fields: fields,
          values: db.json,
          savedText: savedText,
          onSave: save,
        );

    final credentials = credentialFields(db);
    final config = db.engine.configField;
    return SectionGrid([
      section('General', generalFields(db.engine), savedText: 'Saved. A new image is used after a restart.'),
      if (credentials.isNotEmpty)
        EditableSection(
          title: 'Credentials',
          subtitle: db.hasStarted ? 'Must match what is set inside the database.' : 'Used on the first start.',
          fields: credentials,
          values: db.json,
          onSave: (changes) => _saveCredentials(context, save, credentials, changes),
        ),
      if (db.engine == DbEngine.sqlite) section('Database files', sqliteFields),
      if (db.engine == DbEngine.postgresql) section('Initialization', initializationFields(db)),
      if (config != null) _Configuration(db, configurationFields(db).single, save),
      if (db.engine == DbEngine.postgresql) _InitScripts(db),
      section('Resource limits', limitFields),
      section('Health check', healthFields),
      section('Logs and variables', advancedFields),
      if (db.json.str('ports_mappings') != null || db.json.str('custom_docker_run_options') != null) _Container(db),
    ]);
  }

  Future<void> _saveCredentials(
    BuildContext context,
    Future<void> Function(Map<String, Object?>) save,
    List<FieldSpec> fields,
    Map<String, Object?> changes,
  ) async {
    // An emptied password field means "keep it": Coolify refuses an empty password.
    final send = {...changes}..removeWhere((key, value) => value == null);
    if (send.isEmpty) return;
    final passwords = fields.any((f) => f.kind == FieldKind.secret && send.containsKey(f.key));
    if (db.hasStarted) {
      await warnBeforeSaving(
        context,
        title: passwords ? 'Change the password here?' : 'Change the username here?',
        text:
            'This does not change it inside ${db.engine.label}. Change it there first, then save the same value here. If they differ, apps and backups can no longer log in.',
        button: 'Save anyway',
      );
    }
    await save(send);
  }
}

/// The configuration file can hold a password, such as requirepass for Redis.
class _Configuration extends ConsumerWidget {
  const _Configuration(this.db, this.field, this.save);
  final Database db;
  final FieldSpec field;
  final Future<void> Function(Map<String, Object?>) save;

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final saved = db.json.str(field.key) != null;
    if (saved && !await ref.read(appLockProvider.notifier).confirm('Edit the configuration')) return;
    if (!context.mounted) return;
    final ok = await showFormSheet(
      context,
      title: 'Edit configuration',
      fields: [field],
      initial: db.json,
      onSave: save,
    );
    if (ok && context.mounted) toast(context, _restartText, tone: Tone.success);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppSection(
    title: 'Configuration',
    padded: false,
    actions: [
      // Without the current text, saving would silently replace it.
      if (db.canRead(field.key)) AppButton('Edit', icon: LucideIcons.pencil, onPressed: () => _edit(context, ref)),
    ],
    child: AppRows(
      children: [DetailRow(field.label, db.json.str(field.key), secret: true, code: true, emptyText: field.emptyText)],
    ),
  );
}

class _InitScripts extends ConsumerWidget {
  const _InitScripts(this.db);
  final Database db;

  Future<void> _show(BuildContext context, WidgetRef ref, Json script) async {
    // A script can hold passwords.
    if (!await ref.read(appLockProvider.notifier).confirm('Show this script') || !context.mounted) return;
    await showAppSheet<void>(
      context,
      builder: (_) => SheetBody(
        title: script.str('filename') ?? 'Script',
        child: CodeView(script.str('content') ?? '', maxHeight: 420, secret: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scripts = db.initScripts;
    return AppSection(
      title: 'Initialization scripts',
      subtitle: 'SQL files that run once, on the first start. Add or change them on the Coolify website.',
      padded: false,
      child: scripts.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(12),
              child: Text(db.canRead('init_scripts') ? 'No scripts.' : hiddenText, style: context.t.dim),
            )
          : AppRows(
              children: [
                for (final s in scripts)
                  AppRow(title: s.str('filename') ?? 'Script', onTap: () => _show(context, ref, s)),
              ],
            ),
    );
  }
}

class _Container extends StatelessWidget {
  const _Container(this.db);
  final Database db;

  @override
  Widget build(BuildContext context) => AppSection(
    title: 'Container',
    subtitle: 'Coolify only lets you change these on its website.',
    padded: false,
    child: AppRows(
      children: [
        DetailRow('Port mappings', db.json.str('ports_mappings')),
        DetailRow('Custom Docker options', db.json.str('custom_docker_run_options')),
      ],
    ),
  );
}
