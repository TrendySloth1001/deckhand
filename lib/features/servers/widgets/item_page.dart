import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/json.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/items.dart';
import 'common.dart';

/// The page of a key, token, script or destination: what it is, and a way to delete it.
class ItemPage extends ConsumerWidget {
  const ItemPage(this.item, {super.key, required this.deleteText, required this.builder});
  final ItemKey item;
  final String deleteText;
  final List<Widget> Function(Json data) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(itemProvider(item));
    final noun = item.$1.noun;
    final title = value.value?.str('name') ?? '${noun[0].toUpperCase()}${noun.substring(1)}';
    return AppPage(
      title: title,
      narrow: true,
      onRefresh: () => ref.refresh(itemProvider(item).future),
      children: [
        AsyncView(
          value: value,
          onRetry: () => ref.invalidate(itemProvider(item)),
          data: (data) => SectionStack([
            ...builder(data),
            DangerZone(
              title: 'Delete $noun',
              text: deleteText,
              action: AppButton(
                'Delete $noun',
                kind: ButtonKind.danger,
                icon: LucideIcons.trash2,
                onPressed: () async {
                  final done = await confirmAndDelete(
                    context,
                    ref,
                    item,
                    name: data.str('name') ?? noun,
                    text: deleteText,
                  );
                  if (!done || !context.mounted) return null;
                  context.canPop() ? context.pop() : context.go(Routes.more);
                  return null;
                },
              ),
            ),
          ]),
        ),
      ],
    );
  }
}
