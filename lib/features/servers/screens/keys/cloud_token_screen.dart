import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api/json.dart';
import '../../../../core/api/providers.dart';
import '../../../../core/format/format.dart';
import '../../../../ui/ui.dart';
import '../../data/items.dart';
import '../../widgets/common.dart';
import '../../widgets/create_items.dart';
import '../../widgets/item_page.dart';

class CloudTokenScreen extends ConsumerWidget {
  const CloudTokenScreen(this.uuid, {super.key});
  final String uuid;

  ItemKey get _item => (ItemKind.cloudToken, uuid);

  /// A refused token is a normal answer with `valid: false`, not an error.
  Future<void> _validate(BuildContext context, WidgetRef ref) async {
    Object? answer;
    final ok = await runAction(
      context,
      () async => answer = await ref.read(apiProvider).post('/cloud-tokens/$uuid/validate'),
    );
    if (!ok || !context.mounted) return;
    final valid = answer is Map && (answer as Map)['valid'] == true;
    final said = answer is Map ? (answer as Map)['message'] as String? : null;
    toast(
      context,
      said ?? (valid ? 'The token works' : 'The token does not work'),
      tone: valid ? Tone.success : Tone.error,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => ItemPage(
    _item,
    deleteText: 'Coolify can no longer use this account. A token that servers use cannot be deleted.',
    builder: (t) => [
      EditableSection(
        title: 'Token',
        values: t,
        extraActions: [AppButton('Validate', onPressed: () => _validate(context, ref))],
        fields: [
          const FieldSpec('name', 'Name', required: true),
          FieldSpec('provider', 'Provider', editable: false, display: (v) => providerLabel(v as String?)),
          if (t.integer('servers_count') != null)
            FieldSpec(
              'servers_count',
              'Used by',
              editable: false,
              display: (_) => count(t.integer('servers_count')!, 'server'),
            ),
          FieldSpec(
            'token',
            'API token',
            kind: FieldKind.secret,
            editable: false,
            help: 'To change it, add a new token.',
            emptyText: t.containsKey('token') ? 'Not set' : hiddenText,
          ),
        ],
        onSave: (changes) => ref.updateItem(_item, changes),
      ),
    ],
  );
}
