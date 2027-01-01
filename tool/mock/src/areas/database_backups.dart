import '../core/api.dart';
import '../core/serialize.dart';
import '../core/store.dart';
import '../core/validate.dart';
import '../data/factories.dart';
import 'lookup.dart';

const _rules = {
  'frequency': 'string|cron',
  'enabled': 'boolean',
  'save_s3': 'boolean',
  'disable_local_backup': 'boolean',
  'dump_all': 'boolean',
  'backup_now': 'boolean|nullable',
  's3_storage_uuid': 'string|nullable',
  's3_storage_uuids': 'array',
  'databases_to_backup': 'string|nullable',
  'database_backup_retention_amount_locally': 'integer|min:0',
  'database_backup_retention_days_locally': 'integer|min:0',
  'database_backup_retention_max_storage_locally': 'numeric|min:0',
  'database_backup_retention_amount_s3': 'integer|min:0',
  'database_backup_retention_days_s3': 'integer|min:0',
  'database_backup_retention_max_storage_s3': 'numeric|min:0',
  'timeout': 'integer|min:60|max:36000',
  'missing_backup_notification_days': 'integer|min:0|max:365',
};

List<Row> _backups(Row database) => database['_backups']! as List<Row>;
List<Row> _executions(Row backup) => backup['_executions']! as List<Row>;

/// The message is null, not missing, without `read:sensitive`.
Row _execution(Ctx c, Row row) => {...clean(row), 'message': c.sensitive ? row['message'] : null};

/// What `GET /databases` has under `backup_configs`.
List<Row> backupSummaries(Ctx c, Row database) => [
  for (final backup in _backups(database))
    {
      ...clean(backup),
      'latest_log': switch (_executions(backup).firstOrNull) {
        null => null,
        final row => _execution(c, row),
      },
    },
];

void registerBackups(Api api) {
  const path = '/databases/{uuid}/backups';
  Row find(Ctx c, Row database, String missing) =>
      c.store.find(_backups(database), c.p('scheduled_backup_uuid')) ?? c.fail(404, missing);

  api.get(
    path,
    (c) => [
      for (final backup in _backups(findDatabase(c)))
        {
          ...clean(backup),
          'executions': [for (final row in _executions(backup)) _execution(c, row)],
        },
    ],
  );
  api.post(path, (c) {
    c.requireJson();
    validate(c.body, {..._rules, 'frequency': 'required|string|cron'});
    final database = findDatabase(c);
    _requireDeployNow(c);
    final type = '${database['database_type']}';
    if (RegExp('redis|keydb|dragonfly').hasMatch(type)) {
      c.fail(422, 'Scheduled backups are not supported for this database type.');
    }
    final storages = _storages(c);
    if (c.boolean('save_s3') && (storages ?? const []).isEmpty) _needsStorage();
    if (c.boolean('disable_local_backup') && !c.boolean('save_s3')) {
      _localWithoutS3();
    }
    validate(c.body, const {}, allowed: _rules.keys);
    final backup = newBackup(c.store, database, frequency: '${c.body['frequency']}');
    backup['databases_to_backup'] =
        database['postgres_db'] ??
        database['mysql_database'] ??
        database['mariadb_database'] ??
        database['clickhouse_db'];
    _apply(c, backup, storages);
    _backups(database).add(backup);
    if (c.boolean('backup_now')) _run(c, backup, database);
    c.audit('api.database.backup_created', type: 'database', resource: database);
    return c.json({'uuid': backup['uuid'], 'message': 'Backup configuration created successfully.'}, 201);
  });
  api.patch('$path/{scheduled_backup_uuid}', (c) {
    c.requireJson();
    validate(c.body, _rules);
    final database = findDatabase(c);
    _requireDeployNow(c);
    final storages = _storages(c);
    final backup = find(c, database, 'Backup config not found.');
    final saveS3 = c.boolean('save_s3', backup['save_s3'] == true);
    if (c.boolean('save_s3') && storages == null || saveS3 && storages != null && storages.isEmpty) {
      _needsStorage();
    }
    validate(c.body, const {}, allowed: _rules.keys);
    if (c.boolean('disable_local_backup') && !saveS3) _localWithoutS3();
    _apply(c, backup, storages);
    if (!saveS3) backup['disable_local_backup'] = false;
    c.store.touch(backup);
    if (c.boolean('backup_now')) _run(c, backup, database);
    c.audit('api.database.backup_updated', type: 'database', resource: database);
    return {'message': 'Database backup configuration updated'};
  });
  api.delete('$path/{scheduled_backup_uuid}', (c) {
    final database = findDatabase(c);
    _backups(database).remove(find(c, database, 'Backup configuration not found.'));
    c.audit('api.database.backup_deleted', type: 'database', resource: database);
    return {'message': 'Backup configuration and all executions deleted.'};
  });
  api.get('$path/{scheduled_backup_uuid}/executions', (c) {
    final backup = find(c, findDatabase(c), 'Backup configuration not found.');
    return {
      'executions': [
        for (final row in _executions(backup))
          {
            'uuid': row['uuid'],
            'filename': row['filename'],
            'size': row['size'],
            'created_at': isoStamp(DateTime.parse('${row['created_at']}')),
            'message': c.sensitive ? row['message'] : null,
            'status': row['status'],
          },
      ],
    };
  });
  api.delete('$path/{scheduled_backup_uuid}/executions/{execution_uuid}', (c) {
    final database = findDatabase(c);
    final list = _executions(find(c, database, 'Backup configuration not found.'));
    final row = c.store.find(list, c.p('execution_uuid')) ?? c.fail(404, 'Backup execution not found.');
    list.remove(row);
    c.audit('api.database.backup_execution_deleted', type: 'database', resource: database);
    return {'message': 'Backup execution deleted.'};
  });
}

void _requireDeployNow(Ctx c) {
  if (c.boolean('backup_now')) {
    c.requireDeploy(
      'A backup that runs now copies the database on the server, so it needs a token with the deploy permission.',
    );
  }
}

Never _needsStorage() => throw ApiError.invalid({
  's3_storage_uuid': ['The s3_storage_uuid or s3_storage_uuids field is required when save_s3 is true.'],
});

Never _localWithoutS3() => throw ApiError.invalid({
  'disable_local_backup': ['Local backups can only be disabled when save_s3 is true.'],
});

/// The storages of the request, or null when it names none.
List<Row>? _storages(Ctx c) {
  final list = c.has('s3_storage_uuids');
  if (!list && !c.filled('s3_storage_uuid')) return null;
  final uuids = list ? c.body['s3_storage_uuids']! as List<Object?> : [c.body['s3_storage_uuid']];
  final found = [for (final uuid in uuids) ?c.store.find(c.store.s3Storages, '$uuid')];
  if (found.length != uuids.length) {
    throw ApiError.invalid({
      (list ? 's3_storage_uuids' : 's3_storage_uuid'): ['The selected S3 storage is invalid for this team.'],
    });
  }
  return found;
}

void _apply(Ctx c, Row backup, List<Row>? storages) {
  for (final key in _rules.keys) {
    if (c.has(key) && backup.containsKey(key) && !key.startsWith('s3_')) {
      if (key == 'databases_to_backup' && !c.filled(key)) continue;
      backup[key] = c.body[key];
    }
  }
  if (storages != null) {
    backup.addAll({
      's3_storage_id': storages.firstOrNull?['id'],
      's3_storage_uuid': storages.firstOrNull?['uuid'],
      's3_storage_uuids': [for (final row in storages) row['uuid']],
    });
  }
}

void _run(Ctx c, Row backup, Row database) {
  final started = DateTime.now();
  final row = newBackupExecution(c.store, backup, database, at: started, status: 'running');
  _executions(backup).insert(0, row);
  c.store.after(const Duration(seconds: 5), () {
    final works = '${database['status']}'.startsWith('running');
    row.addAll({
      'status': works ? 'success' : 'failed',
      'size': works ? '184320512' : null,
      'message': works ? null : 'The database container is not running.',
      'finished_at': c.store.now,
      'updated_at': c.store.now,
    });
  });
}
