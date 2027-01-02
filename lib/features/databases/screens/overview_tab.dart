import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/json.dart';
import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../ask/data/subject.dart';
import '../../ask/widgets/ask_card.dart';
import '../data/database.dart';
import '../data/engine.dart';
import '../widgets/confirm.dart';
import '../widgets/database_fields.dart';
import '../widgets/public_access.dart';

class OverviewTab extends ConsumerWidget {
  const OverviewTab(this.db, {super.key});
  final Database db;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Gap.m,
    children: [
      _Summary(db),
      AskCard(AskSubject(SubjectKind.database, db.uuid, db.name)),
      SectionGrid([
        if (db.engine.network) _Connection(db),
        if (db.engine.network) PublicAccessSection(db),
        _Details(db),
        if (db.canRead('enable_ssl') && db.engine.network && db.engine != DbEngine.clickhouse) _Ssl(db),
      ]),
    ],
  );
}

class _Summary extends StatelessWidget {
  const _Summary(this.db);
  final Database db;

  @override
  Widget build(BuildContext context) {
    final started = db.json.date('started_at'), online = db.json.date('last_online_at');
    // The part after the last colon, unless that colon belongs to the port of a registry.
    final version = RegExp(r':([^:/@]+)$').firstMatch(db.json.str('image') ?? '')?[1];
    return SummaryCard(
      tone: db.status.tone,
      pulse: db.status.changing,
      title: db.status.label,
      text: !db.stopped && started != null
          ? 'Started ${timeAgo(started)}'
          : db.stopped && online != null
          ? 'Last online ${timeAgo(online)}'
          : db.engine.label,
      metrics: [
        Metric('Type', db.engine.label),
        if (version != null) Metric('Version', version),
        if (db.engine.network) Metric('Access', db.isPublic ? 'Public' : 'Private'),
      ],
    );
  }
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
    final image = db.json.str('image'), description = db.json.str('description');
    final projectName = project?.str('name'), environmentName = environment?.str('name');
    return AppSection(
      title: 'Details',
      padded: false,
      child: AppRows(
        children: [
          if (description != null) FactRow(LucideIcons.textAlignStart, 'Description', description),
          if (image != null) FactRow(LucideIcons.container, 'Image', image, copyable: true),
          if (projectName != null && project?.str('uuid') != null && environmentName != null) ...[
            FactRow(
              LucideIcons.folder,
              'Project',
              projectName,
              onTap: () => context.push(Routes.environment(project!.str('uuid')!, environmentName)),
            ),
            FactRow(LucideIcons.layers, 'Environment', environmentName),
          ],
          if (server?.str('uuid') != null)
            FactRow(
              LucideIcons.server,
              'Server',
              server!.str('name') ?? 'Server',
              onTap: () => context.push(Routes.server(server.str('uuid')!)),
            ),
          FactRow(
            LucideIcons.shieldAlert,
            'Vulnerabilities',
            'Check',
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
