import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/json.dart';
import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/overview.dart';
import '../data/vulnerabilities.dart';
import '../data/words.dart';
import '../widgets/debounced_search.dart';
import '../widgets/finding_sheet.dart';
import '../widgets/pager.dart';
import '../widgets/status_row.dart';

/// What the image scan found in one resource.
class ResourceVulnerabilitiesScreen extends ConsumerStatefulWidget {
  const ResourceVulnerabilitiesScreen({super.key, required this.kind, required this.uuid});
  final ResourceKind kind;
  final String uuid;
  @override
  ConsumerState<ResourceVulnerabilitiesScreen> createState() => _State();
}

class _State extends ConsumerState<ResourceVulnerabilitiesScreen> {
  late FindingsQuery _q = _query();

  FindingsQuery _query({
    String severity = 'all',
    String state = 'all',
    String image = 'all',
    String search = '',
    int page = 1,
  }) => (
    kind: widget.kind,
    uuid: widget.uuid,
    severity: severity,
    state: state,
    image: image,
    search: search,
    page: page,
  );

  /// Any change of a filter starts at the first page.
  void _filter({String? severity, String? state, String? image, String? search}) => setState(
    () => _q = _query(
      severity: severity ?? _q.severity,
      state: state ?? _q.state,
      image: image ?? _q.image,
      search: search ?? _q.search,
    ),
  );

  @override
  Widget build(BuildContext context) {
    // The unfiltered first page says what the resource needs, and stays while the filters change.
    final base = findingsProvider(_query());
    final value = ref.watch(base);
    final resource = ref.watch(securityOverviewProvider).value?.where((r) => r.uuid == widget.uuid).firstOrNull;
    return AppPage(
      title: resource?.name ?? 'Vulnerabilities',
      subtitle: resource == null ? null : const Text('Vulnerabilities'),
      actions: [
        AppIconButton(
          LucideIcons.arrowUpRight,
          label: 'Open ${resource?.name ?? 'resource'}',
          onPressed: () => context.push(resourceRoute(widget.kind, widget.uuid)),
        ),
      ],
      onRefresh: () async {
        ref.invalidate(base);
        ref.invalidate(findingsProvider(_q));
        try {
          await ref.read(base.future);
        } catch (_) {
          // Shown in the page.
        }
      },
      children: [
        AsyncView(
          value: value,
          onRetry: () => ref.invalidate(base),
          data: (r) => r.security == null ? _notScanned(r, resource?.serverUuid) : _scanned(r, r.security!),
        ),
      ],
    );
  }

  Widget _notScanned(ResourceFindings r, String? server) => EmptyState(
    icon: LucideIcons.shield,
    title: 'Not scanned',
    text: switch (r.offReason) {
      'server' => "This resource's server doesn't scan images. You can turn that on in the server's settings.",
      null => 'Coolify scans the image the next time it deploys or starts this resource.',
      _ => 'Image scanning is off for this resource.',
    },
    action: server == null || r.offReason != 'server'
        ? null
        : AppButton(
            'Open server',
            onPressed: () {
              context.push(Routes.server(server));
              return null;
            },
          ),
  );

  Widget _scanned(ResourceFindings r, SecurityInfo s) {
    final images = {for (final i in r.images) ?i.str('image_ref')}.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        AppGrid(
          minWidth: 420,
          children: [
            AppSection(
              title: 'Status',
              padded: false,
              child: AppRows(
                children: [
                  DetailRow('Status', s.label, child: StatusBadge.text(s.label, s.tone)),
                  DetailRow('Found', s.problems == 0 ? 'No known problems' : s.summary),
                  if (s.checkReason != null) DetailRow('Why to check', headline(s.checkReason!)),
                  if (s.endOfLife != null) DetailRow('No longer updated', s.endOfLife),
                  DetailRow('Last scan', dateTime(s.checkedAt)),
                  for (final i in r.images) _image(i),
                ],
              ),
            ),
            if (s.actions.isNotEmpty)
              AppSection(
                title: 'What to do',
                padded: false,
                child: AppRows(
                  children: [
                    for (final a in s.actions)
                      AppRow(
                        title: a.sentence,
                        subtitle: a.image == null ? null : Text(a.image!, maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: a.copy == null
                            ? null
                            : AppIconButton(
                                LucideIcons.copy,
                                size: 15,
                                label: 'Copy ${a.copy}',
                                onPressed: () => copyText(context, a.copy!),
                              ),
                      ),
                  ],
                ),
              ),
          ],
        ),
        if (r.total > 0) ...[
          DebouncedSearch(
            hint: 'ID or package',
            onChanged: (v) => _filter(search: v),
          ),
          FilterBar(
            children: [
              AppSelect(
                label: 'Severity',
                options: const [Option('all', 'Any severity'), ...severities],
                value: _q.severity,
                onChanged: (v) => _filter(severity: v),
              ),
              AppSelect(
                label: 'State',
                options: const [Option('all', 'Any state'), ...findingStates],
                value: _q.state,
                onChanged: (v) => _filter(state: v),
              ),
              if (images.length > 1)
                AppSelect(
                  label: 'Image',
                  options: [const Option('all', 'All images'), for (final i in images) Option(i, i)],
                  value: _q.image,
                  onChanged: (v) => _filter(image: v),
                ),
            ],
          ),
          _findings(),
        ],
      ],
    );
  }

  Widget _image(Json i) {
    final error = i.str('error_code'), status = i.str('scan_status') ?? 'unknown';
    return DetailRow(
      'Image',
      [
        i.str('image_ref') ?? 'Unknown',
        if (error != null)
          'Scan failed: ${headline(error)}'
        else if (status != 'completed')
          'Scan: ${headline(status)}',
        if (i.boolean('truncated') ?? false) 'Too many results, so some are missing.',
      ].join('\n'),
    );
  }

  Widget _findings() {
    final provider = findingsProvider(_q);
    return AsyncView(
      value: ref.watch(provider),
      onRetry: () => ref.invalidate(provider),
      isEmpty: (r) => r.findings.isEmpty,
      empty: const EmptyState(icon: LucideIcons.searchX, title: 'Nothing matches', text: 'Try other filters.'),
      data: (r) {
        final from = (_q.page - 1) * r.perPage + 1;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            AppSection(
              title: 'Vulnerabilities',
              padded: false,
              child: AppRows(
                children: [
                  for (final f in r.findings)
                    StatusRow(
                      title: f.id,
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${f.package} ${f.version}${f.fixedIn == null ? '' : ' → ${f.fixedIn}'}'),
                          Text([f.stateLabel, if (f.exploited) 'Known exploited'].join(' · ')),
                        ],
                      ),
                      status: StatusBadge.text(severityLabel(f.severity), severityTone(f.severity), small: true),
                      onTap: () => showFinding(context, f),
                    ),
                ],
              ),
            ),
            Pager(
              from: from,
              to: from + r.findings.length - 1,
              total: r.total,
              page: _q.page,
              lastPage: (r.total / r.perPage).ceil(),
              onPage: (p) => setState(
                () => _q = _query(severity: _q.severity, state: _q.state, image: _q.image, search: _q.search, page: p),
              ),
            ),
          ],
        );
      },
    );
  }
}
