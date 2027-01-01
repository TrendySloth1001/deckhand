import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/app_lock.dart';
import '../../../ui/ui.dart';

/// Sections under each other, spaced as on a page.
class SectionColumn extends StatelessWidget {
  const SectionColumn(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: Gap.m, children: children);
}

/// Small buttons that wrap onto more lines, above or under a list.
class ButtonWrap extends StatelessWidget {
  const ButtonWrap(this.buttons, {super.key});
  final List<Widget> buttons;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Gap.m, vertical: Gap.xs),
    child: Wrap(spacing: Gap.s, children: buttons),
  );
}

/// A short remark inside a section.
class Note extends StatelessWidget {
  const Note(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(Gap.m),
    child: Text(text, style: context.t.dim),
  );
}

/// Asks for the name to be typed, and then for the phone's own lock. Null means it was called off.
Future<Set<String>?> confirmDelete(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required String text,
  required String name,
  List<ConfirmOption> options = const [],
}) async {
  final lock = ref.read(appLockProvider.notifier);
  final chosen = await confirmAction(
    context,
    title: title,
    text: text,
    button: 'Delete',
    danger: true,
    typeToConfirm: name,
    options: options,
  );
  return chosen != null && await lock.confirm('Delete $name') ? chosen : null;
}
