import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/operations.dart';
import '../resource_ref.dart';

/// Move to another environment, clone, and migrate to another server.
class ResourceOperationsSection extends ConsumerWidget {
  const ResourceOperationsSection(this.resource, {super.key});
  final ResourceRef resource;

  String _page(String uuid) => switch (resource.kind) {
    ResourceKind.application => Routes.application(uuid),
    ResourceKind.database => Routes.database(uuid),
    ResourceKind.service => Routes.service(uuid),
  };

  Future<List<Destination>?> _destinations(BuildContext context, WidgetRef ref) async {
    var found = const <Destination>[];
    final ok = await runAction(context, () async => found = await ref.read(destinationsProvider.future));
    return ok ? found : null;
  }

  FieldSpec _destination(List<Destination> all) => FieldSpec(
    'destination_uuid',
    'Server and network',
    kind: FieldKind.select,
    required: true,
    options: [for (final d in all) Option(d.uuid, '${d.server} / ${d.name}')],
  );

  Future<void> _clone(BuildContext context, WidgetRef ref) async {
    final repository = ref.read(operationsProvider);
    final all = await _destinations(context, ref);
    if (all == null || !context.mounted) return;
    String? copy;
    final ok = await showFormSheet(
      context,
      title: 'Clone resource',
      subtitle: 'Copies the settings and variables into the same environment. This resource stays as it is.',
      saveLabel: 'Clone',
      changesOnly: false,
      initial: {'destination_uuid': all.where((d) => d.serverUuid == resource.serverUuid).firstOrNull?.uuid},
      fields: [
        _destination(all),
        const FieldSpec('name', 'Name', hint: 'Optional', validate: _nameOrEmpty),
        const FieldSpec(
          'clone_volumes',
          'Clone volume data',
          kind: FieldKind.toggle,
          help: 'This resource is stopped while its data is copied, and started again afterwards.',
        ),
      ],
      onSave: (v) async {
        if (v['clone_volumes'] == true) {
          final sure = await confirmAction(
            context,
            title: 'Stop ${resource.name} to copy its data?',
            text: 'It is down while the data is copied, and starts again afterwards.',
            button: 'Stop and clone',
          );
          if (sure == null) throw const FormatException('Nothing was cloned.');
        }
        copy = await repository.clone(resource, {...v}..removeWhere((_, x) => x == null));
      },
    );
    if (!ok || !context.mounted) return;
    toast(context, 'Cloned. This is the copy.', tone: Tone.success);
    if (copy != null) context.push(_page(copy!));
  }

  Future<void> _move(BuildContext context, WidgetRef ref) async {
    final repository = ref.read(operationsProvider);
    var all = const <EnvironmentPlace>[];
    if (!await runAction(context, () async => all = await ref.read(environmentsProvider.future)) || !context.mounted) {
      return;
    }
    final now = resource.environment;
    final others = [
      for (final e in all)
        if (e.projectUuid != resource.projectUuid || (e.uuid != now && e.name != now)) e,
    ];
    final picked = await pickOption<EnvironmentPlace>(
      context,
      title: 'Move to',
      options: [for (final e in others) Option(e, '${e.project} / ${e.name}')],
    );
    if (picked == null || !context.mounted) return;
    final ok = await confirmAction(
      context,
      title: 'Move to ${picked.label}?',
      text: 'What is running now is not touched. Variables shared by the old project or environment no longer apply.',
      button: 'Move',
    );
    if (ok == null || !context.mounted) return;
    if (await runAction(context, () => repository.move(resource, picked.value.uuid), done: 'Moved') &&
        context.mounted) {
      context.pushReplacement(_page(resource.uuid));
    }
  }

  Future<void> _migrate(BuildContext context, WidgetRef ref) async {
    final repository = ref.read(operationsProvider);
    final all = await _destinations(context, ref);
    if (all == null || !context.mounted) return;
    final others = [
      for (final d in all)
        if (resource.serverUuid == null || d.serverUuid != resource.serverUuid) d,
    ];
    if (others.isEmpty) return toast(context, 'There is no other server to move it to.');
    final ok = await showFormSheet(
      context,
      title: 'Migrate to another server',
      subtitle:
          'This stops the resource now. Deploy it again on the new server afterwards. '
          'The old volumes stay on the old server until you remove them.',
      saveLabel: 'Stop and migrate',
      changesOnly: false,
      initial: const {'migrate_volumes': true},
      fields: [
        _destination(others),
        const FieldSpec(
          'migrate_volumes',
          'Migrate volume data',
          kind: FieldKind.toggle,
          help: 'Copies the data to the new server.',
        ),
      ],
      onSave: (v) => repository.migrate(resource, v),
    );
    if (!ok || !context.mounted) return;
    toast(context, 'Migrated. Deploy it to start it on the new server.', tone: Tone.success);
    context.pushReplacement(_page(resource.uuid));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppSection(
    title: 'Resource operations',
    padded: false,
    child: AppRows(
      children: [
        AppRow(
          leading: const RowIcon(LucideIcons.copy),
          title: 'Clone',
          subtitle: const Text('Make a copy, on this server or another one.'),
          onTap: () => _clone(context, ref),
        ),
        AppRow(
          leading: const RowIcon(LucideIcons.folderInput),
          title: 'Move',
          subtitle: const Text('To another project or environment.'),
          onTap: () => _move(context, ref),
        ),
        AppRow(
          leading: const RowIcon(LucideIcons.server),
          title: 'Migrate',
          subtitle: const Text(
            'To another server. The resource is stopped. Coolify does not offer this on its website yet, so back up first.',
          ),
          onTap: () => _migrate(context, ref),
        ),
      ],
    ),
  );
}

String? _nameOrEmpty(Object? v) => v == null || '$v'.length >= 3 ? null : 'Use at least 3 characters.';
