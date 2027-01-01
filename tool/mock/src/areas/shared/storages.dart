import '../../core/api.dart';
import '../../core/serialize.dart';
import '../../core/store.dart';
import '../../core/validate.dart';
import '../../data/factories.dart';
import '../../data/seed_resources.dart';
import '../lookup.dart';

/// Volumes, files and directories of a resource, and the backups of a volume.
void registerStorages(Api api) {
  for (final kind in Kind.values) {
    final path = '/${kind.path}/{uuid}/storages';
    api.get(path, (c) {
      final resource = findResource(c, kind);
      List<Row> of(String storageKind) => [
        for (final row in resource['_storages']! as List<Row>)
          if (row['_kind'] == storageKind) _json(c, kind, resource, row),
      ];
      return {'persistent_storages': of('persistent'), 'file_storages': of('file')};
    });
    api.post(path, (c) => _create(c, kind));
    api.patch(path, (c) => _update(c, kind));
    api.delete('$path/{storage_uuid}', (c) {
      final resource = findResource(c, kind);
      final storage = _find(c, resource);
      if (storage['_backup'] != null) {
        c.fail(422, 'This storage has a backup schedule. Delete the schedule first.');
      }
      (resource['_storages']! as List<Row>).remove(storage);
      c.audit('api.${kind.name}.storage_deleted', type: kind.name, resource: resource);
      return {'message': 'Storage deleted.'};
    });
    _registerBackups(api, kind, '$path/{storage_uuid}/backups');
  }
}

/// A service says which of its containers has the storage.
Row _json(Ctx c, Kind kind, Row resource, Row storage) => {
  ...clean(storage, hide: [if (!c.sensitive) 'content']),
  if (kind == Kind.service) ...{
    'resource_uuid': storage['_owner'],
    'resource_type': subApps(resource).any((row) => row['uuid'] == storage['_owner']) ? 'application' : 'database',
  },
};

Row _find(Ctx c, Row resource) =>
    c.store.find(resource['_storages']! as List<Row>, c.p('storage_uuid')) ?? c.fail(404, 'Storage not found.');

/// Coolify sends these as a text, not as a list of texts.
Never _wrongType(Iterable<String> fields, String type) =>
    throw ApiError.invalid({for (final field in fields) field: "Field '$field' is not valid for type '$type'."});

Object? _create(Ctx c, Kind kind) {
  c.requireJson();
  final resource = findResource(c, kind);
  const rules = {
    'type': 'required|string|in:persistent,file',
    'name': 'string',
    'mount_path': 'required|string',
    'content': 'string|nullable',
    'is_directory': 'boolean',
    'is_host_file': 'boolean',
    'fs_path': 'string',
  };
  final all = {...rules, if (kind == Kind.service) 'resource_uuid': 'required|string'};
  validate(c.body, all, allowed: all.keys);
  var owner = resource;
  String? ownerType;
  if (kind == Kind.service) {
    final uuid = c.body['resource_uuid'] as String?;
    final app = c.store.find(subApps(resource), uuid);
    owner = app ?? c.store.find(subDatabases(resource), uuid) ?? c.fail(404, 'Service resource not found.');
    ownerType = app == null ? r'App\Models\ServiceDatabase' : r'App\Models\ServiceApplication';
  }
  final storages = resource['_storages']! as List<Row>;
  final mountPath = '${c.body['mount_path']}';
  if (!mountPath.startsWith('/')) {
    throw ApiError.invalid({
      'mount_path': ['The mount path must be an absolute path.'],
    });
  }
  final Row storage;
  if (c.body['type'] == 'persistent') {
    if (!c.filled('name')) {
      throw ApiError.invalid({
        'name': ['The name field is required for persistent storages.'],
      });
    }
    final wrong = ['content', 'is_directory', 'is_host_file', 'fs_path'].where(c.has);
    if (wrong.isNotEmpty) _wrongType(wrong, 'persistent');
    final name = '${owner['uuid']}-${c.body['name']}';
    if (storages.any((row) => row['name'] == name)) {
      throw ApiError.invalid({
        'name': ['The name is in use by another storage of this resource.'],
      });
    }
    storage = newVolume(c.store, owner, name: name, path: mountPath, type: ownerType);
  } else {
    if (c.has('name')) _wrongType(['name'], 'file');
    final directory = c.boolean('is_directory');
    final hostFile = c.boolean('is_host_file');
    if (directory && hostFile) {
      throw ApiError.invalid({
        'is_host_file': ['Host file mounts cannot also be directory mounts.'],
      });
    }
    if ((directory || hostFile) && !c.filled('fs_path')) {
      throw ApiError.invalid({
        'fs_path': ['The fs_path field is required for ${directory ? 'directory' : 'host file'} mounts.'],
      });
    }
    if (hostFile && c.filled('content')) {
      throw ApiError.invalid({
        'content': ['Content is not valid for host file mounts.'],
      });
    }
    if (c.filled('content')) _requireDeployForContent(c);
    final root = '/data/coolify/${kind.path}/${resource['uuid']}';
    final asked = c.body['fs_path'] as String?;
    if (directory && asked!.startsWith('/') && !asked.startsWith(root)) {
      c.requireDeploy('A mount outside the resource directory needs a token with the deploy permission.');
    }
    storage = newFileStorage(
      c.store,
      owner,
      fsPath: switch (asked) {
        null => '$root$mountPath',
        _ when asked.startsWith('/') => asked,
        _ => '$root/${asked.replaceFirst('./', '')}',
      },
      path: mountPath,
      content: c.body['content'] as String?,
      directory: directory,
      hostFile: hostFile,
      type: ownerType,
    );
  }
  storages.add(storage);
  c.audit('api.${kind.name}.storage_created', type: kind.name, resource: resource);
  return c.json(_json(c, kind, resource, storage), 201);
}

void _requireDeployForContent(Ctx c) => c.requireDeploy(
  'Coolify writes the file content on the server immediately, so it needs a token with the deploy permission.',
);

Object? _update(Ctx c, Kind kind) {
  c.requireJson();
  final resource = findResource(c, kind);
  const rules = {
    'uuid': 'string',
    'id': 'integer',
    'type': 'required|string|in:persistent,file',
    'is_preview_suffix_enabled': 'boolean',
    'name': 'string',
    'mount_path': 'string',
    'content': 'string|nullable',
  };
  validate(c.body, rules, allowed: rules.keys);
  if (!c.filled('uuid') && !c.filled('id')) {
    throw ApiError.invalid({
      'uuid': ['Either uuid or id is required.'],
    });
  }
  final storage =
      (resource['_storages']! as List<Row>)
          .where(
            (row) =>
                row['_kind'] == c.body['type'] &&
                (c.filled('uuid') ? row['uuid'] == c.body['uuid'] : row['id'] == c.body['id']),
          )
          .firstOrNull ??
      c.fail(404, 'Storage not found.');
  final persistent = c.body['type'] == 'persistent';
  final wrong = [persistent ? 'content' : 'name'].where(c.has);
  if (wrong.isNotEmpty) _wrongType(wrong, '${c.body['type']}');
  if (c.has('content') && c.body['content'] != storage['content']) {
    _requireDeployForContent(c);
  }
  for (final field in ['is_preview_suffix_enabled', 'name', 'mount_path', 'content']) {
    if (c.has(field)) storage[field] = c.body[field];
  }
  c.store.touch(storage);
  c.audit('api.${kind.name}.storage_updated', type: kind.name, resource: resource);
  return _json(c, kind, resource, storage);
}

const _backupDefaults = <String, Object?>{
  'enabled': true,
  'save_s3': false,
  'disable_local_backup': false,
  'stop_during_backup': false,
  'retention_amount_locally': 7,
  'retention_days_locally': 0,
  'retention_max_storage_locally': 0,
  'retention_amount_s3': 7,
  'retention_days_s3': 0,
  'retention_max_storage_s3': 0,
  'timeout': 3600,
  'missing_backup_notification_days': 0,
};

void _registerBackups(Api api, Kind kind, String path) {
  Row schedule(Ctx c) {
    final resource = c.store.find(kind.rows(c.store), c.p('uuid')) ?? c.fail(404, 'Resource not found.');
    return _find(c, resource)['_backup'] as Row? ?? c.fail(404, 'Storage backup schedule not found.');
  }

  api.put(path, (c) {
    c.requireJson();
    final resource = findResource(c, kind);
    if (c.boolean('stop_during_backup')) {
      c.requireDeploy('A backup that stops the containers needs a token with the deploy permission.');
    }
    final storage = _find(c, resource);
    final rules = {
      'frequency': 'required|string|max:255|cron',
      ...each(['enabled', 'save_s3', 'disable_local_backup', 'stop_during_backup'], 'boolean'),
      's3_storage_uuid': 'nullable|string',
      's3_storage_uuids': 'array',
      ...each([
        for (final key in _backupDefaults.keys)
          if (key.startsWith('retention')) key,
      ], 'numeric|min:0'),
      'timeout': 'integer|min:60|max:36000',
      'missing_backup_notification_days': 'integer|min:0|max:365',
    };
    validate(c.body, rules, allowed: rules.keys);
    final saveS3 = c.boolean('save_s3');
    if (c.boolean('disable_local_backup') && !saveS3) {
      throw ApiError.invalid({
        'disable_local_backup': ['Local backups can only be disabled when S3 backups are enabled.'],
      });
    }
    if (storage['_kind'] == 'file' && (storage['is_directory'] != true || storage['is_host_file'] == true)) {
      throw ApiError.invalid({
        'storage_uuid': ['Only directory file storages can be backed up.'],
      });
    }
    final uuids = !saveS3
        ? const <Object?>[]
        : c.has('s3_storage_uuids')
        ? c.body['s3_storage_uuids']! as List<Object?>
        : [c.body['s3_storage_uuid']];
    final usable = {
      for (final row in c.store.s3Storages)
        if (row['is_usable'] == true) row['uuid'],
    };
    if (saveS3 && (uuids.isEmpty || !usable.containsAll(uuids))) {
      throw ApiError.invalid({
        (c.has('s3_storage_uuids') ? 's3_storage_uuids' : 's3_storage_uuid'): [
          'Select a usable S3 storage owned by your team.',
        ],
      });
    }
    final existing = storage['_backup'] as Row?;
    final backup = existing ?? <String, Object?>{...c.store.base(), '_executions': <Row>[]};
    backup.addAll({
      ..._backupDefaults,
      for (final key in _backupDefaults.keys)
        if (c.has(key)) key: c.body[key],
      'frequency': c.body['frequency'],
      's3_storage_uuids': uuids,
    });
    storage['_backup'] = backup;
    c.audit('api.volume_backup.schedule_set', type: kind.name, resource: resource);
    return c.json({
      'uuid': backup['uuid'],
      'message': 'Storage backup schedule ${existing == null ? 'created' : 'updated'}.',
      'storage_uuid': storage['uuid'],
      'storage_type': storage['_kind'] == 'file' ? 'directory' : 'persistent',
      'frequency': backup['frequency'],
      for (final key in _backupDefaults.keys) key: backup[key],
      's3_storage_uuid': uuids.firstOrNull,
      's3_storage_uuids': uuids,
    }, existing == null ? 201 : 200);
  });
  api.get('$path/executions', (c) {
    validate(c.request.url.queryParameters, {'page': 'integer|min:1', 'per_page': 'integer|min:1|max:100'});
    final backup = schedule(c);
    final all = backup['_executions']! as List<Row>;
    final page = int.parse(c.q('page') ?? '1');
    final size = int.parse(c.q('per_page') ?? '50');
    return {
      'uuid': backup['uuid'],
      'storage_uuid': c.p('storage_uuid'),
      'message_included': c.sensitive,
      'executions': [
        for (final row in all.skip((page - 1) * size).take(size))
          {...row}..removeWhere((key, _) => key == 'message' && !c.sensitive),
      ],
      'page': page,
      'per_page': size,
      'total': all.length,
    };
  });
  api.post('$path/run', (c) {
    final backup = schedule(c);
    final execution = volumeExecution(c.store, at: DateTime.now(), status: 'running');
    (backup['_executions']! as List<Row>).insert(0, execution);
    c.store.after(
      const Duration(seconds: 4),
      () => execution.addAll(
        volumeExecution(c.store, uuid: '${execution['uuid']}', at: DateTime.now(), status: 'success', size: 48311902),
      ),
    );
    c.audit('api.volume_backup.run', type: kind.name);
    return {'message': 'Storage backup queued.', 'uuid': backup['uuid'], 'execution_uuid': execution['uuid']};
  });
  api.delete(path, (c) {
    schedule(c);
    _find(c, findResource(c, kind))['_backup'] = null;
    c.audit('api.volume_backup.schedule_deleted', type: kind.name);
    return {'message': 'Storage backup schedule and archives deleted.'};
  });
}
