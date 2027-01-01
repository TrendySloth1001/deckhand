import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/auth/app_lock.dart';
import '../../../ui/ui.dart';

/// Like [EditableSection], for files that can hold passwords: code stays hidden until the phone's
/// owner asks to see or edit it.
class SecretCodeSection extends ConsumerWidget {
  const SecretCodeSection({
    super.key,
    required this.title,
    this.subtitle,
    required this.fields,
    required this.values,
    required this.onSave,
    this.savedText = 'Saved',
  });
  final String title;
  final String? subtitle;
  final List<FieldSpec> fields;
  final Json values;

  /// Gets only what changed. Null when it can't be edited.
  final Future<void> Function(Map<String, Object?> changes)? onSave;
  final String savedText;

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final name = 'Edit ${title.toLowerCase()}';
    if (!await ref.read(appLockProvider.notifier).confirm(name) || !context.mounted) return;
    final ok = await showFormSheet(context, title: name, fields: fields, initial: values, onSave: onSave!);
    if (ok && context.mounted) toast(context, savedText, tone: Tone.success);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppSection(
    title: title,
    subtitle: subtitle,
    padded: false,
    actions: [if (onSave != null) AppButton('Edit', icon: LucideIcons.pencil, onPressed: () => _edit(context, ref))],
    child: AppRows(
      children: [
        for (final f in fields)
          if (f.kind == FieldKind.code)
            DetailRow(f.label, values.str(f.key), help: f.help, secret: true, code: true, emptyText: f.emptyText)
          else
            DetailRow.forField(f, values[f.key]),
      ],
    ),
  );
}
