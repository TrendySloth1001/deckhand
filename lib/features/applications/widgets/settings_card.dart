import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/app_lock.dart';
import '../../../ui/ui.dart';
import '../data/application.dart';
import '../data/save.dart';

/// One group of an application's settings: rows, and a form behind Edit.
class SettingsCard extends ConsumerWidget {
  const SettingsCard(
    this.app, {
    super.key,
    required this.title,
    this.subtitle,
    required this.fields,
    this.extraActions = const [],
    this.footer,
    this.private = false,
  });

  final AppInfo app;
  final String title;
  final String? subtitle;
  final List<FieldSpec> fields;
  final List<Widget> extraActions;
  final Widget? footer;

  /// For files that can hold passwords: code stays hidden until the phone's owner asks to see or edit it.
  final bool private;

  @override
  Widget build(BuildContext context, WidgetRef ref) => private
      ? _private(context, ref)
      : EditableSection(
          title: title,
          subtitle: subtitle,
          fields: [for (final f in fields) app.isHidden(f.key) ? _hidden(f) : f],
          values: app.values,
          extraActions: extraActions,
          footer: footer,
          onSave: (changes) => saveApplication(context, ref, app, changes),
        );

  Widget _private(BuildContext context, WidgetRef ref) {
    final shown = [for (final f in fields) app.isHidden(f.key) ? _hidden(f) : f];
    return AppSection(
      title: title,
      subtitle: subtitle,
      padded: false,
      actions: [
        ...extraActions,
        if (fields.any((f) => f.editable))
          AppButton('Edit', icon: LucideIcons.pencil, onPressed: () => _edit(context, ref, shown)),
      ],
      child: AppRows(
        children: [
          for (final f in shown)
            if (f.kind == FieldKind.code)
              DetailRow(
                f.label,
                app.values[f.key]?.toString(),
                help: f.help,
                secret: true,
                code: true,
                emptyText: f.emptyText,
              )
            else
              DetailRow.forField(f, app.values[f.key]),
          ?footer,
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, List<FieldSpec> shown) async {
    final name = 'Edit ${inSentence(title)}';
    if (!await ref.read(appLockProvider.notifier).confirm(name) || !context.mounted) return;
    final ok = await showFormSheet(
      context,
      title: name,
      fields: shown,
      initial: app.values,
      onSave: (changes) => saveApplication(context, ref, app, changes),
    );
    if (ok && context.mounted) toast(context, 'Saved', tone: Tone.success);
  }

  /// A value this token can't read must not look like "Not set", and isn't required in the form.
  static FieldSpec _hidden(FieldSpec f) => FieldSpec(
    f.key,
    f.label,
    kind: f.kind,
    help: 'Your token can\'t read this. Leave it empty to keep the saved value.',
    hint: f.hint,
    editable: f.editable,
    validate: f.validate,
    visibleWhen: f.visibleWhen,
    emptyText: 'Hidden from your token',
  );
}

/// A setting with two named states, worded as on the website.
FieldSpec choice(
  String key,
  String label, {
  required String on,
  required String off,
  String? help,
  bool Function(Map<String, Object?>)? visibleWhen,
}) => FieldSpec(
  key,
  label,
  kind: FieldKind.select,
  help: help,
  visibleWhen: visibleWhen,
  options: [Option(true, on), Option(false, off)],
  emptyText: off,
);

String? checkNumber(Object? v) => v == null || int.tryParse('$v') != null ? null : 'Enter a number.';
String? Function(Object?) between(num min, num max) =>
    (v) => v == null || (v is num && v >= min && v <= max) ? null : 'Enter a number from $min to $max.';
