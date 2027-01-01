import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/backups.dart';
import '../data/database.dart';
import '../widgets/database_actions.dart';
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
      subtitle: DatabaseStatusLine(db),
      leading: AppLogo(db.name, brands: [db.engine.name], icon: LucideIcons.database, size: 36),
      actions: [if (!db.stopped) ConsoleButton(resource)],
      tabs: AppTabs(tabs: tabs, selected: tab, onSelect: (t) => setState(() => _tab = t)),
      onRefresh: _refresh,
      bottomBar: DatabaseActionBar(db),
      body: tab == 'logs' ? RuntimeLogsView(resource) : null,
      notices: [
        if (value.hasError) Callout('${errorText(value.error!)} Showing what was loaded before.', tone: Tone.warning),
      ],
      children: tab == 'logs'
          ? null
          : [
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
