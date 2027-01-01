import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/json.dart';
import '../../../core/auth/app_lock.dart';
import '../../../core/auth/session.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/items.dart';
import '../data/servers_repository.dart';

/// Stacks the sections of a tab like an [AppPage] does.
class SectionStack extends StatelessWidget {
  const SectionStack(this.children, {super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: 12), w],
    ],
  );
}

/// Loads one part of a server and draws it.
class PartView extends ConsumerWidget {
  const PartView(this.part, {super.key, required this.builder});
  final PartKey part;
  final List<Widget> Function(BuildContext context, Json data) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncView(
    value: ref.watch(serverPartProvider(part)),
    onRetry: () => ref.invalidate(serverPartProvider(part)),
    data: (data) => SectionStack(builder(context, data)),
  );
}

extension PartSave on WidgetRef {
  Future<void> savePart(PartKey part, Map<String, Object?> changes) async {
    await read(serversRepositoryProvider).updatePart(part, changes);
    invalidate(serverPartProvider(part));
  }
}

const hiddenText = "Hidden: your token can't read secrets";

/// A secret setting. Without `read:sensitive` Coolify leaves the field out, which is not the same as empty.
FieldSpec secretField(
  Json values,
  String key,
  String label, {
  FieldKind kind = FieldKind.secret,
  String? help,
  String? hint,
  bool required = false,
}) => FieldSpec(
  key,
  label,
  kind: kind,
  help: help,
  hint: hint,
  required: required && values.containsKey(key),
  emptyText: values.containsKey(key) ? 'Not set' : hiddenText,
);

/// A whole number. The [unit], such as "second" or "%", stands behind the value in the row and under the field.
FieldSpec numberField(
  String key,
  String label, {
  String? help,
  String? unit,
  int min = 1,
  int? max,
  String Function(Object?)? display,
  bool Function(Map<String, Object?>)? visibleWhen,
}) => FieldSpec(
  key,
  label,
  kind: FieldKind.number,
  help: unit == null ? help : [?help, unit == '%' ? 'In percent.' : 'In ${unit}s.'].join(' '),
  display: display ?? (unit == null ? null : (v) => _withUnit(v, unit)),
  visibleWhen: visibleWhen,
  required: true,
  validate: (v) => v is! num || v % 1 != 0
      ? 'Enter a whole number.'
      : v < min || (max != null && v > max)
      ? 'Enter a number ${max == null ? 'of $min or more' : 'from $min to $max'}.'
      : null,
);

/// The form's changes with the two time fields of [key] turned into the one that Coolify takes.
Map<String, Object?> scheduleChanges(Map<String, Object?> changes, String key, String? current) =>
    changes.keys.any((k) => k.startsWith(key)) ? withSchedule(changes, current: current, key: key) : changes;

String _withUnit(Object? v, String unit) {
  final n = num.tryParse('${v ?? ''}');
  if (n == null) return '';
  return unit == '%' ? '$n%' : '$n ${n == 1 ? unit : '${unit}s'}';
}

/// Says which things only the website can do, and opens it there.
class WebsiteSection extends ConsumerWidget {
  const WebsiteSection({super.key, required this.path, required this.text});

  /// Below the address of this Coolify, for example `/server/…`.
  final String path;
  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppSection(
    title: 'On the website',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text, style: context.t.dim),
        const SizedBox(height: 6),
        AppButton(
          'Open the website',
          icon: LucideIcons.externalLink,
          onPressed: () => openLink(context, '${ref.read(sessionProvider).value?.active?.baseUrl}$path'),
        ),
      ],
    ),
  );
}

Future<void> openLink(BuildContext context, String address) => runAction(context, () async {
  if (!await launchUrl(Uri.parse(address), mode: LaunchMode.externalApplication)) {
    throw const FormatException("Couldn't open the browser.");
  }
});

/// Asks for the name and the phone's lock, then deletes. Returns true once deleted.
Future<bool> confirmAndDelete(
  BuildContext context,
  WidgetRef ref,
  ItemKey item, {
  required String name,
  required String text,
}) async {
  final noun = item.$1.noun;
  final ok = await confirmAction(
    context,
    title: 'Delete this $noun?',
    text: text,
    button: 'Delete',
    danger: true,
    typeToConfirm: name,
  );
  if (ok == null || !context.mounted) return false;
  if (!await ref.read(appLockProvider.notifier).confirm('Delete $name') || !context.mounted) return false;
  return runAction(context, () => ref.deleteItem(item), done: 'Deleted');
}

/// Options for picking one of the private keys.
List<Option<Object>> keyOptions(List<Json> keys) => [
  for (final k in keys)
    if (k.boolean('is_git_related') != true)
      Option<Object>(k.str('uuid') ?? '', k.str('name') ?? 'Key', help: k.str('description')),
];
