import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/api/json.dart';
import '../../../../core/format/format.dart';
import '../../../../core/router.dart';
import '../../../../ui/ui.dart';
import '../../data/items.dart';
import '../../data/server.dart';
import '../../data/servers_repository.dart';
import '../../widgets/common.dart';
import '../../widgets/host_key.dart';

class SecurityTab extends ConsumerWidget {
  const SecurityTab(this.server, {super.key});
  final Server server;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SectionStack([
    HostKeySection(server),
    _Patches(server),
    _Vulnerabilities(server.uuid),
    _Scanning(server.uuid),
    EditableSection(
      title: 'Terminal access',
      values: server.settings,
      fields: const [
        FieldSpec(
          'is_terminal_enabled',
          'Terminal on the website',
          kind: FieldKind.toggle,
          help: "Coolify's own terminal for this server and its containers. This app uses its own SSH key instead.",
        ),
      ],
      onSave: (changes) async {
        await ref.read(serversRepositoryProvider).update(server.uuid, changes);
        ref.invalidateServer(server.uuid);
      },
    ),
    WebsiteSection(
      path: '/server/${server.uuid}',
      text:
          "Installing updates, rebooting, scanning the server's own packages and the CA certificate are not part of Coolify's API.",
    ),
  ]);
}

/// What the last check for package updates found. Only the website can run a check or install updates.
class _Patches extends StatelessWidget {
  const _Patches(this.server);
  final Server server;

  @override
  Widget build(BuildContext context) {
    final s = server.settings;
    final result = s.object('patch_check_result');
    final updates = result?.objects('updates') ?? const <Json>[];
    final error = s.str('patch_check_error');
    final security = result?.integer('security_updates');
    return AppSection(
      title: 'Patches',
      subtitle: result == null ? null : 'From the last check',
      padded: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Callout(error, tone: Tone.error),
            ),
          if (result == null && error == null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                s.containsKey('patch_check_result')
                    ? 'Coolify has not checked this server for updates yet.'
                    : "Your token can't read the result of the last check. That needs read:sensitive.",
                style: context.t.dim,
              ),
            ),
          if (result != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: StatusBadge.text(
                updates.isEmpty
                    ? 'Up to date'
                    : '${count(updates.length, 'update')}${security == null || security == 0 ? '' : ', $security for security'}',
                updates.isEmpty ? Tone.success : Tone.warning,
              ),
            ),
          if (updates.isNotEmpty)
            AppRows(
              children: [
                for (final u in updates.take(20))
                  AppRow(
                    title: u.str('package') ?? '',
                    subtitle: Text('${u.str('current_version') ?? '?'} to ${u.str('new_version') ?? '?'}'),
                  ),
                if (updates.length > 20) AppRow(title: 'And ${updates.length - 20} more'),
              ],
            ),
        ],
      ),
    );
  }
}

class _Vulnerabilities extends ConsumerWidget {
  const _Vulnerabilities(this.uuid);
  final String uuid;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppSection(
    title: 'Vulnerabilities',
    subtitle: 'Resources here with an update that fixes a known problem',
    padded: false,
    actions: [AppButton('See all', onPressed: () => context.push(Routes.vulnerabilities))],
    child: AsyncView(
      value: ref.watch(serverProblemsProvider(uuid)),
      onRetry: () => ref.invalidate(serverProblemsProvider(uuid)),
      loading: const SkeletonList(rows: 2),
      isEmpty: (list) => list.isEmpty,
      empty: Padding(
        padding: const EdgeInsets.all(12),
        child: Text('Nothing to update, or images are not scanned here.', style: context.t.dim),
      ),
      data: (list) => AppRows(
        children: [
          for (final r in list)
            AppRow(
              title: r.str('name') ?? '',
              subtitle: Text(r.object('security')?.str('action') ?? r.object('security')?.str('label') ?? ''),
              trailing: StatusBadge.text(
                count(r.object('security')?.integer('problem_count') ?? 0, 'problem'),
                r.object('security')?.str('status') == 'update_now' ? Tone.error : Tone.warning,
                small: true,
              ),
              onTap: () => context.push(switch (r.str('type')) {
                'application' => Routes.application(r.str('uuid')!),
                'service' => Routes.service(r.str('uuid')!),
                _ => Routes.database(r.str('uuid')!),
              }),
            ),
        ],
      ),
    ),
  );
}

class _Scanning extends ConsumerWidget {
  const _Scanning(this.uuid);
  final String uuid;

  static const _times = [
    Option<Object>(300, '5 minutes'),
    Option<Object>(600, '10 minutes'),
    Option<Object>(1200, '20 minutes'),
    Option<Object>(1800, '30 minutes'),
    Option<Object>(3600, '1 hour'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final part = (uuid, ServerPart.scanning);
    return PartView(
      part,
      builder: (context, s) => [
        EditableSection(
          title: 'Image scanning',
          subtitle: 'Looks for known problems in the images on this server.',
          // The CPU limit can come as text or a number.
          values: {...s, 'image_scan_cpus': s.decimal('image_scan_cpus')},
          onSave: (changes) => ref.savePart(part, changes),
          fields: const [
            FieldSpec('is_image_scan_enabled', 'Scan images', kind: FieldKind.toggle),
            FieldSpec(
              'image_scan_memory_mb',
              'Memory limit',
              kind: FieldKind.select,
              options: [Option(1024, '1 GB'), Option(2048, '2 GB'), Option(4096, '4 GB'), Option(8192, '8 GB')],
            ),
            FieldSpec(
              'image_scan_cpus',
              'CPU limit',
              kind: FieldKind.select,
              options: [Option(0.5, 'Half a CPU'), Option(1, '1 CPU'), Option(2, '2 CPUs'), Option(4, '4 CPUs')],
            ),
            FieldSpec('image_scan_syft_timeout', 'Time to list packages', kind: FieldKind.select, options: _times),
            FieldSpec('image_scan_grype_timeout', 'Time to look for problems', kind: FieldKind.select, options: _times),
          ],
          footer: s.boolean('is_image_scan_enabled') != true
              ? null
              : Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    [
                      'Scanner: ${s.str('scanner_state') ?? 'not prepared yet'}',
                      if (s.str('scanner_failed_step') != null) 'failed at ${s.str('scanner_failed_step')}',
                      if (s.date('scanner_built_at') != null) 'updated ${timeAgo(s.date('scanner_built_at'))}',
                      if (s.integer('scanner_disk_used_bytes') != null)
                        'uses ${bytes(s.integer('scanner_disk_used_bytes'))}',
                    ].join(', '),
                    style: context.t.caption,
                  ),
                ),
        ),
      ],
    );
  }
}
