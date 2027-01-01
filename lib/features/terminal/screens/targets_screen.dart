import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../core/ssh/ssh_setup.dart';
import '../../../ui/ui.dart';
import '../data/containers.dart';
import '../data/servers.dart';
import '../../shared_resource/shared_resource.dart';
import '../paths.dart';
import 'setup_screen.dart';

/// The server itself, or one of its running containers.
class TargetsScreen extends ConsumerStatefulWidget {
  const TargetsScreen(this.serverUuid, {super.key, this.of, this.name});
  final String serverUuid;

  /// The uuid and name of an app, database or service, to show only its own containers.
  final String? of, name;

  @override
  ConsumerState<TargetsScreen> createState() => _TargetsScreenState();
}

class _TargetsScreenState extends ConsumerState<TargetsScreen> {
  String _query = '';
  bool _settingUp = false, _opened = false;

  /// Coolify puts the uuid in the name of every container. A single one needs no choice.
  List<RunningContainer> _mine(List<RunningContainer> all) => [
    for (final c in all)
      if (widget.of == null || c.name.contains(widget.of!)) c,
  ];

  void _openOnly(List<RunningContainer> mine) {
    if (widget.of == null || _opened || mine.length != 1) return;
    _opened = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.pushReplacement(Routes.shell(widget.serverUuid, container: mine.single.name));
    });
  }

  @override
  Widget build(BuildContext context) {
    final uuid = widget.serverUuid;
    final server = ref.watch(terminalServerProvider(uuid));
    final setup = ref.watch(sshSetupProvider(uuid));
    if (widget.of != null && setup.hasValue && !(setup.value?.ready ?? false)) _settingUp = true;
    if (_settingUp) return SetupScreen(uuid, onOpen: () => setState(() => _settingUp = false));
    final target = setup.value?.target;
    final containers = ref.watch(runningContainersProvider(uuid)).whenData(_mine);
    if (containers.value case final mine?) _openOnly(mine);
    return AppPage(
      title: widget.name ?? server.value?.name ?? 'Terminal',
      subtitle: widget.of != null
          ? const Text('Console')
          : target == null
          ? null
          : Text('${target.user}@${target.host}'),
      narrow: true,
      onRefresh: () => ref.refresh(runningContainersProvider(uuid).future),
      children: [
        if (widget.of == null)
          AppSection(
            title: 'Server',
            padded: false,
            child: AppRows(
              children: [
                AppRow(
                  leading: const RowIcon(LucideIcons.terminal),
                  title: 'Open a terminal on the server',
                  onTap: () => context.pushReplacement(TerminalPaths.another(uuid)),
                ),
                AppRow(
                  leading: const RowIcon(LucideIcons.keyRound),
                  title: 'SSH settings',
                  subtitle: const Text('Address, keys and removing access'),
                  onTap: () => context.push(TerminalPaths.setup(uuid)),
                ),
              ],
            ),
          ),
        if ((containers.value?.length ?? 0) > 8)
          SearchField(hint: 'Search containers', onChanged: (v) => setState(() => _query = v.toLowerCase())),
        AsyncView(
          value: containers,
          onRetry: () => ref.invalidate(runningContainersProvider(uuid)),
          isEmpty: (list) => list.isEmpty,
          empty: const EmptyState(
            icon: LucideIcons.box,
            title: 'No running containers',
            text: 'Start an application, database or service on this server, then pull to refresh.',
          ),
          data: (list) {
            final shown = [
              for (final c in list)
                if (c.name.toLowerCase().contains(_query)) c,
            ];
            if (shown.isEmpty) {
              return const EmptyState(
                icon: LucideIcons.searchX,
                title: 'No matching containers',
                text: 'Try a different search.',
              );
            }
            return AppSection(
              title: widget.of == null ? 'Running containers' : 'Open a console in',
              padded: false,
              child: AppRows(children: [for (final c in shown) _row(context, c)]),
            );
          },
        ),
      ],
    );
  }

  Widget _row(BuildContext context, RunningContainer c) => AppRow(
    leading: AppLogo(c.name, brands: [?brandOf(c.image)], icon: LucideIcons.box),
    title: c.name,
    subtitle: Text([?c.status, ?c.image].join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis),
    // After a new session, going back leads to the list of sessions.
    onTap: () => widget.of == null
        ? context.pushReplacement(TerminalPaths.another(widget.serverUuid, container: c.name))
        : context.push(Routes.shell(widget.serverUuid, container: c.name)),
  );
}
