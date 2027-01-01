import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/application.dart';
import '../data/repository.dart';
import '../data/security.dart';
import '../widgets/finding_row.dart';
import '../widgets/pager.dart';
import '../widgets/settings_card.dart';

/// What the image scanner found.
class SecurityTab extends ConsumerWidget {
  const SecurityTab(this.app, {super.key});
  final AppInfo app;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = (uuid: app.uuid, state: '', severity: '', search: '', page: 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AsyncView(
          value: ref.watch(appSecurityProvider(q)),
          onRetry: () => ref.invalidate(appSecurityProvider(q)),
          data: (s) => s.offReason != null
              ? _off(context, ref, s.offReason!)
              : s.summary == null
              ? const EmptyState(
                  icon: LucideIcons.shield,
                  title: 'Not scanned yet',
                  text: 'The next deployment scans the image.',
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Summary(s),
                    const SizedBox(height: Gap.m),
                    _Findings(app.uuid),
                  ],
                ),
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
  const _Summary(this.security);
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
        ],
      ),
    );
  }
}

class _Findings extends ConsumerStatefulWidget {
  const _Findings(this.uuid);
  final String uuid;
  @override
  ConsumerState<_Findings> createState() => _FindingsState();
}

class _FindingsState extends ConsumerState<_Findings> {
  String _state = '', _severity = '', _search = '';
  int _page = 0;
  Timer? _typing;

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  void _set(VoidCallback change) => setState(() {
    change();
    _page = 0;
  });

  static const _states = <Option<String>>[
    Option('', 'Any state'),
    Option('fixed', 'Fix available'),
    Option('no_fix', 'No fix yet'),
    Option('ignored', 'Ignored'),
  ];
  static const _severities = <Option<String>>[
    Option('', 'Any severity'),
    Option('critical', 'Critical'),
    Option('high', 'High'),
    Option('medium', 'Medium'),
    Option('low', 'Low'),
    Option('unknown', 'Unknown'),
  ];

  @override
  Widget build(BuildContext context) {
    final q = (uuid: widget.uuid, state: _state, severity: _severity, search: _search, page: _page + 1);
    return AppSection(
      title: 'Findings',
      padded: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(Gap.s),
            child: AppGrid(
              minWidth: 220,
              gap: Gap.s,
              children: [
                SearchField(
                  hint: 'ID or package',
                  onChanged: (v) {
                    _typing?.cancel();
                    _typing = Timer(const Duration(milliseconds: 350), () {
                      if (mounted) _set(() => _search = v.trim());
                    });
                  },
                ),
                AppSelect(label: null, options: _states, value: _state, onChanged: (v) => _set(() => _state = v)),
                AppSelect(
                  label: null,
                  options: _severities,
                  value: _severity,
                  onChanged: (v) => _set(() => _severity = v),
                ),
              ],
            ),
          ),
          AsyncView(
            value: ref.watch(appSecurityProvider(q)),
            onRetry: () => ref.invalidate(appSecurityProvider(q)),
            loading: const Padding(padding: EdgeInsets.all(Gap.m), child: Skeleton()),
            isEmpty: (s) => s.findings.isEmpty,
            empty: EmptyState(
              icon: LucideIcons.shieldCheck,
              title: _state.isEmpty && _severity.isEmpty && _search.isEmpty ? 'Nothing found' : 'No matching findings',
            ),
            data: (s) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppRows(children: [for (final f in s.findings) FindingRow(f)]),
                Pager(page: _page, size: findingsPerPage, total: s.total, onPage: (p) => setState(() => _page = p)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
