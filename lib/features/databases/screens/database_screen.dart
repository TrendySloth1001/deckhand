import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/backups.dart';
import '../data/database.dart';
import 'backups_tab.dart';
import 'overview_tab.dart';
import 'settings_tab.dart';

class DatabaseScreen extends ConsumerStatefulWidget {
  const DatabaseScreen(this.uuid, {super.key, this.tab});
  final String uuid;
  final String? tab;

  @override
  ConsumerState<DatabaseScreen> createState() => _DatabaseScreenState();
}

class _DatabaseScreenState extends ConsumerState<DatabaseScreen> {
  late String _tab = widget.tab ?? 'overview';

  @override
  void didUpdateWidget(DatabaseScreen old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab) _tab = widget.tab ?? 'overview';
  }

  List<AppTab> _tabs(Database db) => [
    const AppTab('overview', 'Overview'),
    const AppTab('logs', 'Logs'),
    const AppTab('environment', 'Environment'),
    const AppTab('settings', 'Settings'),
    if (db.engine.backups) const AppTab('backups', 'Backups'),
    const AppTab('storage', 'Storage'),
    const AppTab('containers', 'Containers'),
    const AppTab('manage', 'Manage'),
  ];

  Future<void> _refresh() async {
    if (_tab == 'backups') ref.invalidate(backupsProvider(widget.uuid));
    final db = ref.read(databaseProvider(widget.uuid)).value;
    if (db != null) refreshSections(ref, ResourceRef(kind: ResourceKind.database, uuid: db.uuid, name: db.name));
    ref.invalidate(databaseProvider(widget.uuid));
    await ref.read(databaseProvider(widget.uuid).future);
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(databaseProvider(widget.uuid));
    final db = value.value;
    if (db == null) {
      return AppPage(
        title: 'Database',
        onRefresh: _refresh,
        children: [
          AsyncView(
            value: value,
            onRetry: () => ref.invalidate(databaseProvider(widget.uuid)),
            data: (_) => const SizedBox.shrink(),
          ),
        ],
      );
    }
    final tabs = _tabs(db);
    final tab = tabs.any((t) => t.id == _tab) ? _tab : 'overview';
    final resource = db.ref;
    return AppPage(
      title: db.name,
      titleWidget: Row(
        children: [
          Icon(db.engine.icon, size: 16, color: context.c.fgDim),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              db.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.t.page.copyWith(fontSize: 17),
            ),
          ),
        ],
      ),
      subtitle: Row(
        children: [
          Flexible(child: StatusBadge(db.status, small: true)),
          Flexible(child: Text('  ·  ${db.engine.label}', maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      ),
      tabs: AppTabs(tabs: tabs, selected: tab, onSelect: (t) => setState(() => _tab = t)),
      onRefresh: _refresh,
      bottomBar: _Actions(db),
      body: tab == 'logs' ? RuntimeLogsView(resource) : null,
      children: tab == 'logs'
          ? null
          : [
              if (value.hasError)
                Callout('${errorText(value.error!)} Showing what was loaded before.', tone: Tone.warning),
              ...switch (tab) {
                'environment' => [EnvVarsSection(resource)],
                'settings' => [SettingsTab(db)],
                'backups' => [BackupsTab(db)],
                'storage' => [StoragesSection(resource)],
                'containers' => [ContainersSection(resource)],
                'manage' => [TagsSection(resource), ResourceOperationsSection(resource), DangerSection(resource)],
                _ => [OverviewTab(db)],
              },
            ],
    );
  }
}

class _Actions extends ConsumerWidget {
  const _Actions(this.db);
  final Database db;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(databaseRepositoryProvider);

    Future<void> run(Future<void> Function(String) action, String done) async {
      await runAction(context, () => action(db.uuid), done: done);
      // Also after a failure: it usually means the status shown here was old.
      if (context.mounted) ref.invalidate(databaseProvider(db.uuid));
    }

    if (db.stopped) {
      return ActionBar(
        buttons: [
          AppButton(
            'Start',
            icon: LucideIcons.play,
            kind: ButtonKind.primary,
            expand: true,
            onPressed: () => run(repository.start, 'Starting'),
          ),
        ],
      );
    }
    return ActionBar(
      buttons: [
        AppButton(
          'Restart',
          icon: LucideIcons.rotateCw,
          expand: true,
          onPressed: () async {
            final ok = await confirmAction(
              context,
              title: 'Restart ${db.name}?',
              text: 'Apps lose their connection for a moment. New settings are used from then on.',
              button: 'Restart',
            );
            if (ok != null) await run(repository.restart, 'Restarting');
            return null;
          },
        ),
        AppButton(
          'Stop',
          icon: LucideIcons.square,
          expand: true,
          onPressed: () async {
            final ok = await confirmAction(
              context,
              title: 'Stop ${db.name}?',
              text: 'Apps that use this database stop working until you start it again. The data stays.',
              button: 'Stop',
              danger: true,
            );
            if (ok != null) await run(repository.stop, 'Stopping');
            return null;
          },
        ),
      ],
    );
  }
}
