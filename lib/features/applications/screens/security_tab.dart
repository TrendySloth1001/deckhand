import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/application.dart';
import '../data/repository.dart';
import '../data/security.dart';
import '../widgets/settings_card.dart';

/// What the image scanner found.
class SecurityTab extends ConsumerWidget {
  const SecurityTab(this.app, {super.key});
  final AppInfo app;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = appSecurityProvider(app.uuid);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AsyncView(
          value: ref.watch(provider),
          onRetry: () => ref.invalidate(provider),
          data: (s) => s.offReason != null
              ? _off(context, ref, s.offReason!)
              : s.summary == null
              ? const EmptyState(
                  icon: LucideIcons.shield,
                  title: 'Not scanned yet',
                  text: 'The next deployment scans the image.',
                )
              : _Summary(app, s),
        ),
        const SizedBox(height: Gap.m),
        SettingsCard(
          app,
          title: 'Scan settings',
          fields: const [
            FieldSpec(
              'is_image_scan_enabled',
              'Scan this app',
              kind: FieldKind.toggle,
              help: 'Scanning must also be on for the server.',
            ),
          ],
        ),
      ],
    );
  }

  Widget _off(BuildContext context, WidgetRef ref, String reason) {
    final server = ref.watch(appServersProvider(app.uuid)).value?.where((s) => s.primary).firstOrNull;
    return reason == 'server'
        ? EmptyState(
            icon: LucideIcons.shieldOff,
            title: 'Image scanning is off for ${server?.server ?? 'this server'}',
            text: 'Turn it on in the settings of the server.',
            action: server == null
                ? null
                : AppButton('Open server', onPressed: () => context.push(Routes.server(server.serverUuid))),
          )
        : const EmptyState(
            icon: LucideIcons.shieldOff,
            title: 'Image scanning is off for this app',
            text: 'Turn on Scan this app below.',
          );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.app, this.security);
  final AppInfo app;
  final AppSecurity security;

  @override
  Widget build(BuildContext context) {
    final s = security.summary!;
    final status = s.str('status');
    int n(String k) => s.integer('${k}_count') ?? 0;
    return AppSection(
      title: 'Security',
      subtitle: 'Checked ${timeAgo(s.date('checked_at'))}',
      padded: false,
      child: AppRows(
        children: [
          DetailRow('Status', null, child: StatusBadge.text(s.str('label') ?? 'Unknown', securityTone(status))),
          DetailRow(
            'Problems',
            n('problem') == 0
                ? 'None'
                : '${n('problem')} (${n('critical')} critical, ${n('high')} high, ${n('medium')} medium)',
          ),
          if (n('exploited') > 0) DetailRow('Used by attackers', '${n('exploited')}, according to CISA'),
          if (s.str('check_reason') case final why?) DetailRow('Why', why),
          for (final a in s.objects('actions'))
            DetailRow('What to do', a.str('sentence') ?? a.str('copy'), copyable: a.str('copy') != null),
          for (final i in security.images)
            DetailRow(
              i.failed ? 'Image, the scan failed' : 'Image',
              '${i.ref}${i.truncated ? '\nToo many results: only a part is shown.' : ''}',
              copyable: !i.truncated,
            ),
          AppRow(
            title: 'Vulnerabilities',
            subtitle: Text(security.total == 0 ? 'Nothing found' : '${security.total} found'),
            onTap: () => context.push(Routes.vulnerabilitiesOf('application', app.uuid)),
          ),
        ],
      ),
    );
  }
}
