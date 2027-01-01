import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api/json.dart';
import '../../../../core/format/format.dart';
import '../../../../ui/ui.dart';
import '../../data/items.dart';
import '../../widgets/common.dart';
import '../../widgets/create_items.dart';
import '../../widgets/item_page.dart';
import '../../widgets/secret_code.dart';

class CloudInitScreen extends ConsumerWidget {
  const CloudInitScreen(this.uuid, {super.key});
  final String uuid;

  ItemKey get _item => (ItemKind.cloudInit, uuid);

  @override
  Widget build(BuildContext context, WidgetRef ref) => ItemPage(
    _item,
    deleteText: 'Servers that were made with it stay as they are.',
    builder: (s) => [
      SecretCodeSection(
        title: 'Script',
        subtitle: 'Changed ${timeAgo(s.date('updated_at'))}',
        values: s,
        fields: [
          const FieldSpec('name', 'Name', required: true),
          if (s.containsKey('script'))
            scriptField
          else
            const FieldSpec('script', 'Script', editable: false, emptyText: hiddenText),
        ],
        onSave: (changes) => ref.updateItem(_item, changes),
      ),
    ],
  );
}
