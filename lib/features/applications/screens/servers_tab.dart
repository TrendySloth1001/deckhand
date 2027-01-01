import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/app_lock.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/application.dart';
import '../data/repository.dart';

/// The servers an application is deployed to.
class ServersTab extends ConsumerWidget {
  const ServersTab(this.app, {super.key});
  final AppInfo app;

  Future<void> _add(BuildContext context, WidgetRef ref, List<AppServer> used) async {
    final repo = ref.read(applicationRepositoryProvider);
    List<AppServer>? all;
    if (!await runAction(context, () async => all = await ref.read(allDestinationsProvider.future))) return;
    if (!context.mounted) return;
    final servers = {for (final s in used) s.serverUuid};
    final free = [
      for (final s in all!)
        if (!servers.contains(s.serverUuid) && !s.swarm) s,
    ];
    if (free.isEmpty) return toast(context, 'Every server is already in use here.');
    final pick = await pickOption<String>(
      context,
      title: 'Add a server',
      options: [for (final s in free) Option(s.destinationUuid, s.server, help: 'Network ${s.network}')],
    );
    if (pick == null || !context.mounted) return;
    final done = await runAction(
      context,
      () => repo.addDestination(app.uuid, pick.value),
      done: 'Added. Deploy to start it there.',
    );
    if (done && context.mounted) ref.invalidate(appServersProvider(app.uuid));
  }

  Future<void> _remove(BuildContext context, WidgetRef ref, AppServer s) async {
    final repo = ref.read(applicationRepositoryProvider);
    final ok = await confirmAction(
      context,
      title: 'Remove ${s.server}?',
      text:
          '${app.name} is no longer deployed there. A container that still runs there may have to be removed by hand.',
      button: 'Remove',
      danger: true,
      typeToConfirm: s.server,
    );
    if (ok == null || !await ref.read(appLockProvider.notifier).confirm('Remove ${s.server}') || !context.mounted) {
      return;
    }
    final done = await runAction(
      context,
      () => repo.removeDestination(app.uuid, s.destinationUuid),
      done: 'Server removed',
    );
    if (done && context.mounted) ref.invalidate(appServersProvider(app.uuid));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncView(
    value: ref.watch(appServersProvider(app.uuid)),
    onRetry: () => ref.invalidate(appServersProvider(app.uuid)),
    data: (servers) => AppSection(
      title: 'Servers',
      subtitle: app.isCompose
          ? 'Docker Compose applications run on one server.'
          : 'Each deployment goes to all of them.',
      padded: false,
      actions: [
        if (!app.isCompose) AppButton('Add', icon: LucideIcons.plus, onPressed: () => _add(context, ref, servers)),
      ],
      child: AppRows(
        children: [
          for (final s in servers)
            AppRow(
              title: s.server,
              subtitle: Text('${s.primary ? 'Primary, network' : 'Network'} ${s.network}'),
              leading: const RowIcon(LucideIcons.server),
              onTap: () => context.push(Routes.server(s.serverUuid)),
              chevron: s.primary,
              trailing: s.primary
                  ? null
                  : AppIconButton(
                      LucideIcons.trash2,
                      size: 16,
                      label: 'Remove ${s.server}',
                      onPressed: () => _remove(context, ref, s),
                    ),
            ),
        ],
      ),
    ),
  );
}
