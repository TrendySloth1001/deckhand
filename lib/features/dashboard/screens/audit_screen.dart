import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/audit.dart';
import '../widgets/audit_event_sheet.dart';
import '../widgets/debounced_search.dart';
import '../widgets/pager.dart';
import '../widgets/status_row.dart';

class AuditScreen extends ConsumerStatefulWidget {
  const AuditScreen({super.key});
  @override
  ConsumerState<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends ConsumerState<AuditScreen> {
  AuditQuery _q = (search: '', action: 'all', source: 'all', page: 1);

  /// Any change of a filter starts at the first page.
  void _filter({String? search, String? action, String? source}) => setState(
    () => _q = (search: search ?? _q.search, action: action ?? _q.action, source: source ?? _q.source, page: 1),
  );

  void _page(int page) => setState(() => _q = (search: _q.search, action: _q.action, source: _q.source, page: page));

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(auditProvider(_q));
    final actions = ref.watch(auditActionsProvider).value ?? const [];
    final filtered = _q.search.isNotEmpty || _q.action != 'all' || _q.source != 'all';
    return AppPage(
      title: 'Audit log',
      onRefresh: () async {
        ref.invalidate(auditProvider(_q));
        ref.invalidate(auditActionsProvider);
        try {
          await ref.read(auditProvider(_q).future);
        } catch (_) {
          // Shown in the list.
        }
      },
      children: [
        DebouncedSearch(
          hint: 'Search activity',
          onChanged: (v) => _filter(search: v),
        ),
        FilterBar(
          children: [
            AppSelect(
              label: 'Action',
              options: [const Option('all', 'All actions'), ...actions],
              value: _q.action,
              onChanged: (v) => _filter(action: v),
            ),
            AppSelect(
              label: 'Source',
              options: auditSources,
              value: _q.source,
              onChanged: (v) => _filter(source: v),
            ),
          ],
        ),
        AsyncView(
          value: value,
          onRetry: () => ref.invalidate(auditProvider(_q)),
          isEmpty: (p) => p.events.isEmpty,
          empty: EmptyState(
            icon: LucideIcons.scrollText,
            title: 'No activity found',
            text: filtered ? 'Try other filters.' : 'Team actions will appear here as they happen.',
          ),
          data: (p) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              AppSection(padded: false, child: AppRows(children: [for (final e in p.events) _row(e)])),
              Pager(from: p.from, to: p.to, total: p.total, page: _q.page, lastPage: p.lastPage, onPage: _page),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(AuditEvent e) => StatusRow(
    title: e.title,
    leading: StatusDot(e.isWarning ? Tone.warning : Tone.neutral),
    subtitle: Text([?e.resourceName, e.actor, timeAgo(e.at)].join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis),
    status: AppTag(auditSourceLabel(e.source)),
    onTap: () => showAuditEvent(context, e),
  );
}
