import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/ui.dart';
import '../data/terminal_session.dart';
import '../data/terminals.dart';

Future<void> renameSession(BuildContext context, TerminalSession session) => showFormSheet(
  context,
  title: 'Rename session',
  fields: [
    FieldSpec(
      'name',
      'Name',
      help: 'Leave it empty to use the usual name.',
      validate: (v) => '${v ?? ''}'.trim().length > 40 ? 'Use at most 40 letters.' : null,
    ),
  ],
  initial: {'name': session.name},
  changesOnly: false,
  onSave: (v) async => session.rename('${v['name'] ?? ''}'),
);

/// Asks first while something may still run. True once it is closed.
Future<bool> closeSession(BuildContext context, WidgetRef ref, TerminalSession session) async {
  final terminals = ref.read(terminalsProvider.notifier);
  if (session.phase == ShellPhase.open) {
    final ok = await confirmAction(
      context,
      title: 'Close this session?',
      text: 'Programs that are still running in it stop.',
      button: 'Close session',
    );
    if (ok == null) return false;
  }
  terminals.close(session);
  return true;
}

Future<void> closeAllSessions(BuildContext context, WidgetRef ref) async {
  final terminals = ref.read(terminalsProvider.notifier);
  final ok = await confirmAction(
    context,
    title: 'Close all sessions?',
    text: 'Programs that are still running in them stop.',
    button: 'Close all',
    danger: true,
  );
  if (ok != null) terminals.closeAll();
}
