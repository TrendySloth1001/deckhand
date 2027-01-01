import 'package:flutter/widgets.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../ui/ui.dart';

/// Saves, and if another resource already has the domain, shows which one and offers to save anyway.
Future<void> saveWithConflictCheck(BuildContext context, Future<void> Function({bool force}) save) async {
  try {
    await save();
  } on ApiException catch (e) {
    if (e.conflicts.isEmpty || !context.mounted) rethrow;
    final used = [
      for (final c in e.conflicts) '${c.str('domain')} is used by ${c.str('resource_name') ?? 'another resource'}.',
    ];
    final ok = await confirmAction(
      context,
      title: 'Domain already in use',
      text:
          '${used.join('\n')}\n\nOnly one of them will be reachable there, and which one can change. Certificates may fail too.',
      button: 'Save anyway',
      danger: true,
    );
    if (ok == null) {
      throw const ApiException(ApiErrorKind.validation, 'Not saved. Choose a domain that nothing else uses.');
    }
    await save(force: true);
  }
}
