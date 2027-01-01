import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/tags.dart';
import '../widgets/common.dart';

/// The team's tags: make, rename, delete, and deploy everything that has one.
class TagsScreen extends ConsumerWidget {
  const TagsScreen({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, [Tag? tag]) async {
    final repository = ref.read(tagRepositoryProvider);
    final ok = await showFormSheet(
      context,
      title: tag == null ? 'New tag' : 'Rename tag',
      saveLabel: tag == null ? 'Create' : 'Save',
      initial: {'name': tag?.name},
      fields: const [
        FieldSpec('name', 'Name', required: true, help: 'Coolify writes tags in small letters.', validate: _long),
      ],
      onSave: (v) => tag == null ? repository.create('${v['name']}') : repository.rename(tag.uuid, '${v['name']}'),
    );
    if (!ok || !context.mounted) return;
    ref.invalidate(tagsProvider);
    toast(context, tag == null ? 'Tag created' : 'Saved', tone: Tone.success);
  }

  Future<void> _deploy(BuildContext context, WidgetRef ref, Tag tag) async {
    final repository = ref.read(tagRepositoryProvider);
    final chosen = await confirmAction(
      context,
      title: 'Deploy everything tagged ${tag.name}?',
      text: 'Every application with this tag is deployed, and every service with it is restarted.',
      button: 'Deploy',
      options: const [ConfirmOption('force', 'Build without cache', help: 'Slower.')],
    );
    if (chosen == null || !context.mounted) return;
    TagDeploy? r;
    final ok = await runAction(
      context,
      () async => r = await repository.deploy(tag.name, force: chosen.contains('force')),
    );
    if (!ok || !context.mounted) return;
    final n = r!.deployments;
    toast(
      context,
      n > 0 ? '${count(n, 'deployment')} started. Follow under Activity.' : r!.messages.firstOrNull ?? 'Started',
      tone: n > 0 ? Tone.success : Tone.neutral,
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Tag tag) async {
    final repository = ref.read(tagRepositoryProvider);
    final ok = await confirmDelete(
      context,
      ref,
      title: 'Delete this tag?',
      text: 'It is taken off every resource that has it. The resources stay.',
      name: tag.name,
    );
    if (ok == null || !context.mounted) return;
    await runAction(context, () => repository.delete(tag.uuid), done: 'Tag deleted');
    if (context.mounted) ref.invalidate(tagsProvider);
  }

  void _menu(BuildContext context, WidgetRef ref, Tag tag) => showActions(
    context,
    title: tag.name,
    actions: [
      SheetAction(
        'Deploy',
        LucideIcons.rocket,
        () => _deploy(context, ref, tag),
        help: 'All applications and services with this tag.',
      ),
      SheetAction('Rename', LucideIcons.pencil, () => _edit(context, ref, tag)),
      SheetAction('Delete', LucideIcons.trash2, () => _delete(context, ref, tag), danger: true),
    ],
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    title: 'Tags',
    narrow: true,
    onRefresh: () => ref.refresh(tagsProvider.future),
    actions: [AppIconButton(LucideIcons.plus, label: 'New tag', onPressed: () => _edit(context, ref))],
    children: [
      AsyncView(
        value: ref.watch(tagsProvider),
        onRetry: () => ref.invalidate(tagsProvider),
        isEmpty: (t) => t.isEmpty,
        empty: EmptyState(
          icon: LucideIcons.tag,
          title: 'No tags',
          text: 'Tags group resources, so you can deploy them together.',
          action: AppButton('New tag', onPressed: () => _edit(context, ref)),
        ),
        data: (tags) => AppSection(
          title: count(tags.length, 'tag'),
          padded: false,
          child: AppRows(
            children: [
              for (final t in tags)
                AppRow(leading: const RowIcon(LucideIcons.tag), title: t.name, onTap: () => _menu(context, ref, t)),
            ],
          ),
        ),
      ),
    ],
  );
}

String? _long(Object? v) => '${v ?? ''}'.trim().length < 2 ? 'Use at least 2 characters.' : null;
