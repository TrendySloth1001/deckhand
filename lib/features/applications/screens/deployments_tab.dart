import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/application.dart';
import '../data/deployments.dart';
import '../widgets/app_actions.dart';
import '../widgets/deployment_row.dart';
import '../widgets/pager.dart';
import '../widgets/settings_card.dart';

class DeploymentsTab extends ConsumerStatefulWidget {
  const DeploymentsTab(this.app, {super.key});
  final AppInfo app;
  @override
  ConsumerState<DeploymentsTab> createState() => _DeploymentsTabState();
}

class _DeploymentsTabState extends ConsumerState<DeploymentsTab> {
  bool _images = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppSegmented(
        options: const [Option(false, 'History'), Option(true, 'Rollback')],
        value: _images,
        onChanged: (v) => setState(() => _images = v),
      ),
      const SizedBox(height: Gap.m),
      if (_images) _Images(widget.app) else _History(widget.app),
    ],
  );
}

class _History extends ConsumerStatefulWidget {
  const _History(this.app);
  final AppInfo app;
  @override
  ConsumerState<_History> createState() => _HistoryState();
}

class _HistoryState extends ConsumerState<_History> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final at = (uuid: widget.app.uuid, page: _page, size: deploymentsPerPage);
    return AsyncView(
      value: ref.watch(appDeploymentsProvider(at)),
      onRetry: () => ref.invalidate(appDeploymentsProvider(at)),
      isEmpty: (d) => d.total == 0,
      empty: const EmptyState(
        icon: LucideIcons.rocket,
        title: 'No deployments yet',
        text: 'Press Deploy to make the first one.',
      ),
      data: (d) => AppSection(
        title: 'Deployments',
        subtitle: '${d.total} in total',
        padded: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppRows(children: [for (final row in d.rows) DeploymentRow(widget.app, row)]),
            Pager(page: _page, size: deploymentsPerPage, total: d.total, onPage: (p) => setState(() => _page = p)),
          ],
        ),
      ),
    );
  }
}

class _Images extends ConsumerWidget {
  const _Images(this.app);
  final AppInfo app;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AsyncView(
        value: ref.watch(rollbackImagesProvider(app.uuid)),
        onRetry: () => ref.invalidate(rollbackImagesProvider(app.uuid)),
        data: (images) => AppSection(
          title: 'Rollback images',
          subtitle: 'Goes back to an image that is already built, without building again.',
          padded: false,
          child: images.isEmpty
              ? const EmptyState(
                  icon: LucideIcons.layers,
                  title: 'No rollback images',
                  text: 'No earlier images are on this server or in the registry.',
                )
              : AppRows(
                  children: [
                    for (final i in images)
                      AppRow(
                        title: i.tag.length > 20 ? shortCommit(i.tag) : i.tag,
                        subtitle: Text('${i.fromRegistry ? 'Deployed' : 'Built'} ${timeAgo(i.createdAt)}'),
                        trailing: i.current
                            ? StatusBadge.text('Current', Tone.success)
                            : AppButton(
                                'Roll back',
                                onPressed: () => AppActions(context, ref, app).rollBack(i.tag, shortCommit(i.tag)),
                              ),
                      ),
                  ],
                ),
        ),
      ),
      const SizedBox(height: Gap.m),
      SettingsCard(
        app,
        title: 'Images to keep',
        fields: [
          FieldSpec(
            'docker_images_to_keep',
            'Images to keep',
            kind: FieldKind.number,
            required: true,
            help: '0 keeps only the running image. Preview images are always removed during cleanup.',
            validate: between(0, 100),
          ),
        ],
      ),
    ],
  );
}
