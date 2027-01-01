import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/ui.dart';
import '../data/tags.dart';
import '../resource_ref.dart';

/// The tags on a resource, and the team's other tags to add with one tap.
class TagsSection extends ConsumerWidget {
  const TagsSection(this.resource, {super.key});
  final ResourceRef resource;

  void _reload(WidgetRef ref) {
    ref.invalidate(resourceTagsProvider(resource));
    ref.invalidate(tagsProvider);
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final repository = ref.read(tagRepositoryProvider);
    List<String> names(Object? v) => [
      for (final n in '${v ?? ''}'.split(RegExp(r'[\s,]+')))
        if (n.isNotEmpty) n,
    ];
    final ok = await showFormSheet(
      context,
      title: 'Add tags',
      saveLabel: 'Add',
      changesOnly: false,
      fields: [
        FieldSpec(
          'tag_name',
          'Tag names',
          required: true,
          hint: 'production api',
          help: 'Put spaces between them. New names become tags of the team.',
          validate: (v) => names(v).any((n) => n.length < 2) ? 'A tag needs at least 2 characters.' : null,
        ),
      ],
      onSave: (v) => repository.attach(resource, names(v['tag_name'])),
    );
    if (ok && context.mounted) _reload(ref);
  }

  Future<void> _change(BuildContext context, WidgetRef ref, Future<void> Function() action) async {
    await runAction(context, action);
    if (context.mounted) _reload(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(resourceTagsProvider(resource));
    final mine = {for (final t in value.value ?? const <Tag>[]) t.uuid};
    final others = [
      for (final t in ref.watch(tagsProvider).value ?? const <Tag>[])
        if (!mine.contains(t.uuid)) t,
    ];
    final repository = ref.watch(tagRepositoryProvider);
    return AppSection(
      title: 'Tags',
      actions: [if (value.hasValue) AppButton('Add', icon: LucideIcons.plus, onPressed: () => _add(context, ref))],
      child: AsyncView(
        value: value,
        loading: const Skeleton(height: 24),
        onRetry: () => _reload(ref),
        data: (tags) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (tags.isEmpty)
              Text('No tags on this resource.', style: context.t.dim)
            else
              Wrap(
                spacing: Gap.s,
                runSpacing: Gap.s,
                children: [
                  for (final t in tags)
                    AppTag(t.name, onRemove: () => _change(context, ref, () => repository.detach(resource, t.uuid))),
                ],
              ),
            if (others.isNotEmpty) ...[
              const SizedBox(height: Gap.m),
              Text('Add one of the team', style: context.t.caption),
              Wrap(
                spacing: Gap.s,
                children: [
                  for (final t in others.take(12))
                    AppButton(
                      t.name,
                      icon: LucideIcons.plus,
                      onPressed: () => _change(context, ref, () => repository.attach(resource, [t.name])),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
