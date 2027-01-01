import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/app_lock.dart';
import '../../../ui/ui.dart';

String? _checkName(Object? v) => v is String && v.length < 3 ? 'Use at least 3 characters.' : null;

const nameField = FieldSpec('name', 'Name', required: true, validate: _checkName);
const descriptionField = FieldSpec('description', 'Description', emptyText: 'No description');

/// The name and description of a project or an environment.
class NameSection extends StatelessWidget {
  const NameSection({super.key, required this.title, required this.name, this.description, required this.onSave});
  final String title;
  final String name;
  final String? description;
  final Future<void> Function(Map<String, Object?> changes) onSave;

  @override
  Widget build(BuildContext context) => EditableSection(
    title: title,
    fields: const [nameField, descriptionField],
    values: {'name': name, 'description': description},
    onSave: onSave,
  );
}

/// Deletes something after its name is typed and the phone's owner agrees.
class DeleteZone extends ConsumerWidget {
  const DeleteZone({
    super.key,
    required this.what,
    required this.name,
    required this.text,
    required this.warning,
    this.blocked = false,
    required this.onDelete,
    required this.onDeleted,
  });

  /// In lower case, for example `project`.
  final String what;
  final String name;
  final String text;

  /// What the last question says will happen.
  final String warning;

  /// True while something still uses it, which Coolify doesn't allow.
  final bool blocked;
  final Future<void> Function() onDelete;
  final VoidCallback onDeleted;

  @override
  Widget build(BuildContext context, WidgetRef ref) => DangerZone(
    title: 'Delete $what',
    text: text,
    action: AppButton(
      'Delete $what',
      icon: LucideIcons.trash2,
      kind: ButtonKind.danger,
      onPressed: blocked ? null : () => _delete(context, ref),
    ),
  );

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final lock = ref.read(appLockProvider.notifier);
    final sure = await confirmAction(
      context,
      title: 'Delete this $what?',
      text: warning,
      button: 'Delete',
      danger: true,
      typeToConfirm: name,
    );
    if (sure == null || !await lock.confirm('Delete $name') || !context.mounted) return;
    final done = '${what[0].toUpperCase()}${what.substring(1)} deleted';
    if (await runAction(context, onDelete, done: done)) onDeleted();
  }
}
