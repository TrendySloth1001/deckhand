import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/json.dart';
import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/database.dart';
import '../data/engine.dart';
import '../widgets/confirm.dart';
import '../widgets/database_fields.dart';
import '../widgets/public_access.dart';

class OverviewTab extends ConsumerWidget {
  const OverviewTab(this.db, {super.key});
  final Database db;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SectionGrid([
    if (db.engine.network) _Connection(db),
    if (db.engine.network) PublicAccessSection(db),
    _Details(db),
    if (db.canRead('enable_ssl') && db.engine.network && db.engine != DbEngine.clickhouse) _Ssl(db),
  ]);
}

class _Connection extends StatelessWidget {
  const _Connection(this.db);
  final Database db;

  @override
  Widget build(BuildContext context) {
    final readable = db.canRead('internal_db_url');
    return AppSection(
      title: 'Connection',
      subtitle: 'The addresses hold the password.',
      padded: false,
      child: AppRows(
        children: [
          DetailRow(
            'Internal address',
            db.json.str('internal_db_url'),
            secret: true,
            help: 'For apps on the same server and network.',
            emptyText: readable ? 'Not set' : hiddenText,
          ),
          DetailRow(
            'Public address',
            db.json.str('external_db_url'),
            secret: true,
            help: 'For connections from outside. It only works while public access is on.',
            emptyText: !db.isPublic
                ? 'Off. Turn on public access to get one.'
                : readable
                ? 'Not set'
                : hiddenText,
          ),
        ],
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details(this.db);
  final Database db;

  @override
  Widget build(BuildContext context) {
    final project = db.project, environment = db.environment, server = db.server;
    final place = [?project?.str('name'), ?environment?.str('name')].join(' / ');
    return AppSection(
      title: 'Details',
      padded: false,
      child: AppRows(
        children: [
          DetailRow('Type', db.engine.label),
          DetailRow('Image', db.json.str('image'), copyable: true),
          if (db.json.str('description') != null) DetailRow('Description', db.json.str('description')),
          if (!db.stopped && db.hasStarted) DetailRow('Started', timeAgo(db.json.date('started_at'))),
          if (db.stopped && db.json.str('last_online_at') != null)
            DetailRow('Last online', timeAgo(db.json.date('last_online_at'))),
          if (server?.str('uuid') != null)
            AppRow(
              title: server!.str('name') ?? 'Server',
              subtitle: const Text('Server'),
              onTap: () => context.push(Routes.server(server.str('uuid')!)),
            ),
          if (place.isNotEmpty && project?.str('uuid') != null && environment?.str('name') != null)
            AppRow(
              title: place,
              subtitle: const Text('Project and environment'),
              onTap: () => context.push(Routes.environment(project!.str('uuid')!, environment!.str('name')!)),
            ),
          AppRow(
            title: 'Vulnerabilities',
            subtitle: const Text('Known problems in the image'),
            onTap: () => context.push('${Routes.vulnerabilities}/database/${db.uuid}'),
          ),
        ],
      ),
    );
  }
}

class _Ssl extends StatelessWidget {
  const _Ssl(this.db);
  final Database db;

  @override
  Widget build(BuildContext context) {
    final on = db.json.boolean('enable_ssl') ?? false;
    return AppSection(
      title: 'SSL',
      subtitle: "Coolify only lets you change this on its website.",
      padded: false,
      child: AppRows(
        children: [
          DetailRow(
            'SSL',
            on ? 'On' : 'Off',
            child: StatusBadge.text(on ? 'On' : 'Off', on ? Tone.success : Tone.neutral),
          ),
          if (on && db.json.str('ssl_mode') != null) DetailRow('Mode', db.json.str('ssl_mode')),
        ],
      ),
    );
  }
}
