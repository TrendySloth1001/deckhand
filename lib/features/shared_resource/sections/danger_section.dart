import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/operations.dart';
import '../resource_ref.dart';
import '../widgets/common.dart';

/// Delete, with choices for volumes, networks and configuration. Goes back once deleted.
class DangerSection extends ConsumerWidget {
  const DangerSection(this.resource, {super.key});
  final ResourceRef resource;

  String get _what => resource.kind.name;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final repository = ref.read(operationsProvider);
    const options = [
      ConfirmOption('delete_volumes', 'Delete its volumes', initial: true, help: 'All stored data is lost.'),
      ConfirmOption('delete_connected_networks', 'Delete its networks', initial: true),
      ConfirmOption('delete_configurations', 'Delete its configuration files', initial: true),
      ConfirmOption('docker_cleanup', 'Clean up Docker', initial: true, help: 'Removes unused images and containers.'),
      ConfirmOption('delete_backups', 'Delete its backups', help: 'Left off, the backups are kept.'),
    ];
    final chosen = await confirmDelete(
      context,
      ref,
      title: 'Delete this $_what?',
      text: 'Its containers are stopped and removed. This cannot be undone.',
      name: resource.name,
      options: options,
    );
    if (chosen == null || !context.mounted) return;
    final ok = await runAction(
      context,
      () => repository.delete(resource, {for (final o in options) o.id: chosen.contains(o.id)}),
      done: 'Coolify is deleting ${resource.name}',
    );
    if (!ok || !context.mounted) return;
    context.canPop() ? context.pop() : context.go(Routes.projects);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => DangerZone(
    title: 'Delete $_what',
    text: 'Stops and removes ${resource.name}, with the data and settings you choose. It can\'t be restored.',
    action: AppButton(
      'Delete $_what',
      icon: LucideIcons.trash2,
      kind: ButtonKind.danger,
      onPressed: () => _delete(context, ref),
    ),
  );
}
