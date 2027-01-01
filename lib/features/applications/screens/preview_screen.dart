import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/app_lock.dart';
import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/application.dart';
import '../data/previews.dart';
import '../data/repository.dart';
import '../data/save.dart';
import '../widgets/compose_domains.dart';
import '../widgets/links.dart';

/// One preview deployment: what it is, its domains and its logs.
class PreviewScreen extends ConsumerStatefulWidget {
  const PreviewScreen(this.uuid, this.pr, {super.key});
  final String uuid;
  final int pr;
  @override
  ConsumerState<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends ConsumerState<PreviewScreen> {
  String _tab = 'details';

  ({String uuid, int pr}) get _at => (uuid: widget.uuid, pr: widget.pr);
  ApplicationRepository get _repo => ref.read(applicationRepositoryProvider);

  void _reload() {
    ref.invalidate(previewProvider(_at));
    ref.invalidate(previewsProvider(widget.uuid));
  }

  Future<void> _deploy({bool force = false}) async {
    Queued? said;
    final ok = await runAction(
      context,
      () async => said = await _repo.savePreview(widget.uuid, {'pull_request_id': widget.pr, if (force) 'force': true}),
    );
    if (!ok || !mounted) return;
    _reload();
    toast(context, said!.message);
    if (said!.deployment case final id?) context.push(Routes.deployment(id));
  }

  Future<void> _delete() async {
    final name = 'Preview ${widget.pr}';
    final ok = await confirmAction(
      context,
      title: 'Delete preview #${widget.pr}?',
      text: 'Its containers and volumes are removed. The application itself stays.',
      button: 'Delete',
      danger: true,
      typeToConfirm: name,
    );
    if (ok == null || !await ref.read(appLockProvider.notifier).confirm('Delete $name') || !mounted) return;
    final done = await runAction(context, () => _repo.deletePreview(widget.uuid, widget.pr), done: 'Deleting preview');
    if (!done || !mounted) return;
    ref.invalidate(previewsProvider(widget.uuid));
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.application(widget.uuid, tab: 'previews'));
    }
  }

  Future<void> _save(Json body) async {
    await sendWithDomainCheck(context, body, (b) => _repo.updatePreview(widget.uuid, widget.pr, b));
    if (mounted) _reload();
  }

  /// Saving with a new tag and `instant_deploy: false` only changes the preview.
  Future<void> _editTag(AppPreview p) async {
    final ok = await showFormSheet(
      context,
      title: 'Edit preview',
      initial: {'docker_tag': p.dockerTag},
      fields: const [FieldSpec('docker_tag', 'Docker tag', required: true)],
      onSave: (v) async =>
          _repo.savePreview(widget.uuid, {'pull_request_id': widget.pr, ...v, 'instant_deploy': false}),
    );
    if (ok && mounted) {
      toast(context, 'Saved. Deploy to use it.', tone: Tone.success);
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(previewProvider(_at));
    final app = ref.watch(applicationProvider(widget.uuid)).value;
    final preview = value.value;
    final logs = _tab == 'logs' && app != null;
    return AppPage(
      title: 'Preview #${widget.pr}',
      subtitle: app == null ? null : Text(app.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [
        if (preview != null)
          AppIconButton(
            LucideIcons.ellipsisVertical,
            label: 'More actions',
            onPressed: () => showActions(
              context,
              title: 'Preview #${widget.pr}',
              actions: [
                SheetAction(
                  'Deploy without cache',
                  LucideIcons.hammer,
                  () => _deploy(force: true),
                  help: 'Builds everything again. Slower.',
                ),
                SheetAction('Delete', LucideIcons.trash2, _delete, danger: true),
              ],
            ),
          ),
      ],
      tabs: AppTabs(
        tabs: const [AppTab('details', 'Details'), AppTab('logs', 'Logs')],
        selected: _tab,
        onSelect: (t) => setState(() => _tab = t),
      ),
      bottomBar: preview == null
          ? null
          : ActionBar(
              buttons: [AppButton('Deploy', kind: ButtonKind.primary, expand: true, onPressed: _deploy)],
            ),
      onRefresh: () async {
        try {
          final _ = await ref.refresh(previewProvider(_at).future);
        } catch (_) {
          // The page itself shows the error.
        }
      },
      body: logs
          ? RuntimeLogsView(
              ResourceRef(kind: ResourceKind.application, uuid: app.uuid, name: app.name),
              subPath: 'previews/${widget.pr}',
            )
          : null,
      children: logs
          ? null
          : [
              AsyncView(
                value: value,
                onRetry: () => ref.invalidate(previewProvider(_at)),
                data: (p) => AppGrid(minWidth: 420, children: [_details(p), if (app != null) _domains(app, p)]),
              ),
            ],
    );
  }

  Widget _details(AppPreview p) => AppSection(
    title: 'Details',
    padded: false,
    actions: [if (p.dockerTag != null) AppButton('Edit', icon: LucideIcons.pencil, onPressed: () => _editTag(p))],
    child: AppRows(
      children: [
        DetailRow('Status', null, child: StatusBadge(p.status)),
        if (p.dockerTag != null) DetailRow('Docker tag', p.dockerTag, copyable: true),
        if (isWebLink(p.url)) LinkRow(p.url!, label: 'Pull request #${p.pr}', subtitle: p.url),
        DetailRow('Last online', timeAgo(p.lastOnlineAt)),
        DetailRow('Created', dateTime(p.createdAt)),
      ],
    ),
  );

  Widget _domains(AppInfo app, AppPreview p) {
    if (app.isCompose) {
      return ComposeDomainsSection(
        services: [
          for (final s in app.servicesWith(p.services))
            if (!s.isDatabase) s.withPorts(p.ports),
        ],
        // One name that Coolify doesn't accept fails the whole request, so services with nothing to keep are left out.
        onSave: (list) => _save({
          'docker_compose_domains': [
            for (final s in list)
              if (s['domain'] != '' || s['redirect'] != null) s,
          ],
        }),
      );
    }
    return EditableSection(
      title: 'Domains',
      values: {'domains': p.ownDomains.map(p.ports.put).join('\n')},
      savedText: 'Saved. Deploy to use it.',
      fields: const [
        FieldSpec(
          'domains',
          'Domains',
          kind: FieldKind.multiline,
          hint: 'https://',
          help: 'One per line. Add a port, as in https://app.example.com:3000, if it goes to another one.',
          emptyText: 'None',
        ),
      ],
      onSave: (v) => _save({'domains': splitDomains(v['domains'] as String?).join(',')}),
      footer: p.ownDomains.isEmpty
          ? null
          : Padding(
              padding: const EdgeInsets.fromLTRB(Gap.m, 0, Gap.m, Gap.s),
              child: Align(
                alignment: Alignment.centerLeft,
                child: AppButton(
                  'Open',
                  icon: LucideIcons.externalLink,
                  onPressed: () => openOneOf(context, p.ownDomains),
                ),
              ),
            ),
    );
  }
}
