import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/auth/app_lock.dart';
import '../../../ui/ui.dart';

/// Asks for the name to be typed and then for the phone's lock. Null means it was called off.
Future<Set<String>?> confirmDelete(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required String text,
  required String name,
  List<ConfirmOption> options = const [],
  String button = 'Delete',
}) async {
  final lock = ref.read(appLockProvider.notifier);
  final chosen = await confirmAction(
    context,
    title: title,
    text: text,
    button: button,
    danger: true,
    typeToConfirm: name,
    options: options,
  );
  if (chosen == null || !await lock.confirm('$button $name')) return null;
  return chosen;
}

/// A warning in front of saving a form. Saying no keeps the form open with what was typed.
Future<void> warnBeforeSaving(
  BuildContext context, {
  required String title,
  required String text,
  required String button,
}) async {
  final ok = await confirmAction(context, title: title, text: text, button: button, danger: true);
  if (ok == null) throw const FormatException('Nothing was saved.');
}

/// Like [errorText], with the reason Coolify gives for a single field. For sheets that are not a form.
String problemText(Object error) => switch (unwrapError(error)) {
  ApiException(:final fieldErrors) when fieldErrors.isNotEmpty => fieldErrors.values.join(' '),
  final e => errorText(e),
};

/// Stacks sections on a phone and puts them in two columns on a tablet.
class SectionGrid extends StatelessWidget {
  const SectionGrid(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => AppGrid(minWidth: 440, children: children);
}
