import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/search.dart';
import '../data/vulnerabilities.dart';
import '../widgets/pager.dart';
import '../widgets/status_row.dart';

/// Every resource with what its last image scan found, worst first.
class VulnerabilitiesScreen extends ConsumerStatefulWidget {
  const VulnerabilitiesScreen({super.key});
  @override
  ConsumerState<VulnerabilitiesScreen> createState() => _VulnerabilitiesScreenState();
}

class _VulnerabilitiesScreenState extends ConsumerState<VulnerabilitiesScreen> {
  String _status = 'all';
  String _severity = 'all';
  bool _showUnchecked = false;

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(securityOverviewProvider);
    return AppPage(
      title: 'Vulnerabilities',
      onRefresh: () async {
        ref.invalidate(securityOverviewProvider);
        try {
          await ref.read(securityOverviewProvider.future);
        } catch (_) {
          // Shown in the list.
        }
      },
      children: [
        Text('What each resource needs, from its last image scan.', style: context.t.dim),
        FilterBar(
          children: [
            AppSelect(
              label: 'Status',
              options: const [Option('all', 'All statuses'), ...securityStatuses],
              value: _status,
              onChanged: (v) => setState(() => _status = v),
            ),
            AppSelect(
              label: 'Severity',
              // The overview counts only these three.
              options: [const Option('all', 'Any severity'), ...severities.take(3)],
              value: _severity,
              onChanged: (v) => setState(() => _severity = v),
            ),
          ],
        ),
        AsyncView(
          value: value,
          onRetry: () => ref.invalidate(securityOverviewProvider),
          isEmpty: (l) => l.isEmpty,
          empty: const EmptyState(
            icon: LucideIcons.shieldCheck,
            title: 'No resources yet',
            text: 'Your resources show here once you add some.',
          ),
          data: _list,
        ),
      ],
    );
  }

  Widget _list(List<ResourceSecurity> all) {
    final hideUnchecked = _status == 'all' && !_showUnchecked;
    final unchecked = all.where((r) => r.security.status == 'not_checked').length;
    final shown = [
      for (final r in all)
        if (_status == 'all' || r.security.status == _status)
          if (_severity == 'all' || r.security.countOf(_severity) > 0)
            if (!hideUnchecked || r.security.status != 'not_checked') r,
    ];
    final filtered = _status != 'all' || _severity != 'all';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (shown.isEmpty)
          EmptyState(
            icon: LucideIcons.shieldCheck,
            title: filtered ? 'No matching resources' : 'No resource was scanned yet',
            text: filtered
                ? 'Try other filters.'
                : 'Coolify scans an image when it deploys or starts it on a server that scans images.',
          )
        else
          AppSection(padded: false, child: AppRows(children: [for (final r in shown) _row(r)])),
        if (_status == 'all' && _severity == 'all' && unchecked > 0)
          Row(
            children: [
              Expanded(
                child: Text(
                  '${count(unchecked, 'resource')} ${unchecked == 1 ? 'was' : 'were'} not scanned.',
                  style: context.t.caption,
                ),
              ),
              AppButton(
                _showUnchecked ? 'Hide' : 'Show',
                kind: ButtonKind.ghost,
                onPressed: () {
                  setState(() => _showUnchecked = !_showUnchecked);
                  return null;
                },
              ),
            ],
          ),
      ],
    );
  }

  Widget _row(ResourceSecurity r) {
    final s = r.security;
    return StatusRow(
      title: r.name,
      leading: RowIcon(kindIcon(r.kind)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (s.action != null) Text(s.action!, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(
            s.problems > 0 ? s.summary : (s.checkedAt == null ? 'Never scanned' : 'Scanned ${timeAgo(s.checkedAt)}'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
      status: StatusBadge.text(s.label, s.tone, small: true),
      onTap: () => context.push('/vulnerabilities/${r.kind.name}/${r.uuid}'),
    );
  }
}
