import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api/json.dart';
import '../../../../core/auth/app_lock.dart';
import '../../../../core/format/format.dart';
import '../../../../ui/ui.dart';
import '../../../shared_resource/shared_resource.dart';
import '../../data/server.dart';
import '../../data/servers_repository.dart';
import '../../widgets/common.dart';

class CleanupTab extends ConsumerWidget {
  const CleanupTab(this.server, {super.key});
  final Server server;

  static const _when = 'docker_cleanup_frequency';
  PartKey get _part => (server.uuid, ServerPart.cleanup);

  Future<void> _run(BuildContext context, WidgetRef ref, Json now) async {
    final chosen = await confirmAction(
      context,
      title: 'Clean up Docker now?',
      text: 'Removes stopped containers that Coolify manages, unused images and the build cache.',
      button: 'Clean up',
      options: [
        ConfirmOption(
          'volumes',
          'Also delete unused volumes',
          help: 'Data of stopped containers is lost for good.',
          initial: now.boolean('delete_unused_volumes') ?? false,
        ),
        ConfirmOption(
          'networks',
          'Also delete unused networks',
          initial: now.boolean('delete_unused_networks') ?? false,
        ),
      ],
    );
    if (chosen == null || !context.mounted) return;
    if (chosen.contains('volumes') &&
        (!await ref.read(appLockProvider.notifier).confirm('Delete unused volumes') || !context.mounted)) {
      return;
    }
    await runAction(
      context,
      () => ref
          .read(serversRepositoryProvider)
          .runCleanup(server.uuid, volumes: chosen.contains('volumes'), networks: chosen.contains('networks')),
      done: 'Cleanup started',
    );
    ref.invalidate(cleanupRunsProvider(server.uuid));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => PartView(
    _part,
    builder: (context, s) => [
      EditableSection(
        title: 'Schedule',
        values: {
          ...s,
          ...timeValues(s.str(_when), key: _when),
        },
        extraActions: [AppButton('Run now', icon: LucideIcons.play, onPressed: () => _run(context, ref, s))],
        onSave: (changes) => ref.savePart(_part, scheduleChanges(changes, _when, s.str(_when))),
        fields: [
          ...timeFields(
            server.settings.str('server_timezone') ?? "the server's time zone",
            key: _when,
            label: 'Cleanup frequency',
            current: s.str(_when),
          ),
          const FieldSpec(
            'force_docker_cleanup',
            'Cleanup trigger',
            kind: FieldKind.select,
            options: [Option(true, 'On every schedule'), Option(false, 'When the disk threshold is passed')],
          ),
          numberField(
            'docker_cleanup_threshold',
            'Disk threshold',
            unit: '%',
            max: 99,
            help: 'How full the disk has to be.',
            visibleWhen: (v) => v['force_docker_cleanup'] == false,
          ),
        ],
      ),
      EditableSection(
        title: 'Advanced cleanup',
        subtitle: 'These can remove data that you may still need.',
        values: s,
        onSave: (changes) => ref.savePart(_part, changes),
        fields: const [
          FieldSpec(
            'delete_unused_volumes',
            'Delete unused volumes',
            kind: FieldKind.toggle,
            help: 'Removes volumes that no running container uses, for good.',
          ),
          FieldSpec('delete_unused_networks', 'Delete unused networks', kind: FieldKind.toggle),
          FieldSpec(
            'disable_application_image_retention',
            'Old application images',
            kind: FieldKind.select,
            help: 'Without old images you cannot roll back.',
            options: [Option(false, 'Keep the ones set per application'), Option(true, 'Delete all')],
          ),
        ],
      ),
      _History(server.uuid),
    ],
  );
}

class _History extends ConsumerWidget {
  const _History(this.uuid);
  final String uuid;

  static ResourceStatus _status(Json run) => switch (run.str('status')) {
    'success' => const ResourceStatus('Done', Tone.success),
    'failed' => const ResourceStatus('Failed', Tone.error),
    'running' => const ResourceStatus('Running', Tone.accent, changing: true),
    final s => ResourceStatus(s ?? 'Unknown', Tone.neutral),
  };

  /// The message is either text or a JSON list of commands with their output.
  static String _output(Json run) {
    final raw = run.str('message');
    if (raw == null) return 'No output.';
    try {
      final list = jsonDecode(raw);
      if (list is List) {
        return [for (final c in jsonList(list)) '\$ ${c['command']}\n${c['output'] ?? ''}'].join('\n\n');
      }
    } on FormatException {
      // Plain text.
    }
    return raw;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppSection(
    title: 'Recent runs',
    padded: false,
    child: AsyncView(
      value: ref.watch(cleanupRunsProvider(uuid)),
      onRetry: () => ref.invalidate(cleanupRunsProvider(uuid)),
      isEmpty: (runs) => runs.isEmpty,
      empty: const EmptyState(icon: LucideIcons.history, title: 'No cleanup has run yet'),
      data: (runs) => AppRows(
        children: [
          for (final r in runs)
            AppRow(
              title: dateTime(r.date('created_at')),
              subtitle: r.date('finished_at') == null
                  ? null
                  : Text('Took ${duration(r.date('finished_at')!.difference(r.date('created_at') ?? DateTime.now()))}'),
              trailing: StatusBadge(_status(r), small: true),
              onTap: () => showAppSheet<void>(
                context,
                builder: (_) => SheetBody(
                  title: 'Cleanup, ${dateTime(r.date('created_at'))}',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [StatusBadge(_status(r)), const SizedBox(height: 10), CodeView(_output(r))],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
