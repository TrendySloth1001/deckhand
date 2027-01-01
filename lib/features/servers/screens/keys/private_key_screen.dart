import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api/json.dart';
import '../../../../ui/ui.dart';
import '../../data/items.dart';
import '../../widgets/common.dart';
import '../../widgets/create_items.dart';
import '../../widgets/item_page.dart';

class PrivateKeyScreen extends ConsumerWidget {
  const PrivateKeyScreen(this.uuid, {super.key});
  final String uuid;

  ItemKey get _item => (ItemKind.key, uuid);

  Future<void> _replace(BuildContext context, WidgetRef ref) async {
    final ok = await showFormSheet(
      context,
      title: 'Replace the private key',
      subtitle: 'Add the new public key to every server that uses this key first, or Coolify loses access.',
      saveLabel: 'Replace',
      changesOnly: false,
      fields: [privateKeyField],
      onSave: (v) => ref.updateItem(_item, v),
    );
    if (ok && context.mounted) toast(context, 'Key replaced', tone: Tone.success);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => ItemPage(
    _item,
    deleteText: 'Coolify can no longer sign in with it. A key that is in use cannot be deleted.',
    builder: (k) => [
      if (k.boolean('is_weak') == true)
        const Callout('This key is weak. Make a new Ed25519 key and use that instead.', tone: Tone.warning),
      EditableSection(
        title: 'General',
        values: k,
        fields: const [FieldSpec('name', 'Name', required: true), FieldSpec('description', 'Description')],
        onSave: (changes) => ref.updateItem(_item, changes),
      ),
      AppSection(
        title: 'Key',
        padded: false,
        actions: [AppButton('Replace', onPressed: () => _replace(context, ref))],
        child: AppRows(
          children: [
            DetailRow('Type', keyTypeLabel(k)),
            DetailRow(
              'Public key',
              k.str('public_key'),
              copyable: true,
              help: 'Add this line to ~/.ssh/authorized_keys on the server.',
            ),
            DetailRow('Fingerprint', k.str('fingerprint'), copyable: true),
            DetailRow(
              'Private key',
              k.str('private_key'),
              secret: true,
              emptyText: k.containsKey('private_key') ? 'Not set' : hiddenText,
            ),
          ],
        ),
      ),
    ],
  );
}
