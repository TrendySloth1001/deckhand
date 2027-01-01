import '../core/api.dart';
import '../core/store.dart';
import '../core/validate.dart';

/// Restoring a dump into a database, for databases and the databases of a service.
void registerImports(Api api, String path, Row Function(Ctx c) find) {
  api.post('$path/uploads', (c) {
    find(c);
    // The body is a multipart form; only its parts' headers and short fields matter here.
    String? field(String name) =>
        RegExp('name="?$name"?[^\\r\\n]*\\r?\\n(?:[^\\r\\n]+\\r?\\n)*\\r?\\n([^\\r\\n]*)').firstMatch(c.rawBody)?[1];
    final upload = field('upload_id');
    final file = RegExp('filename="([^"]+)"').firstMatch(c.rawBody)?[1];
    if (upload == null || file == null) {
      throw ApiError.invalid({
        if (upload == null) 'upload_id': ['The upload id field is required.'],
        if (file == null) 'file': ['The file field is required.'],
      });
    }
    final index = int.tryParse(field('dzchunkindex') ?? '') ?? 0;
    final total = int.tryParse(field('dztotalchunkcount') ?? '') ?? 1;
    if (index + 1 < total) {
      return {'upload_id': upload, 'done': ((index + 1) * 100 / total).round(), 'status': true};
    }
    return c.json({
      'upload_id': upload,
      'filename': file,
      'mime_type': 'application/octet-stream',
      'size': int.tryParse(field('dztotalfilesize') ?? '') ?? c.rawBody.length,
    }, 201);
  });
  api.post(path, (c) {
    final database = find(c);
    const rules = {
      'source': 'required|string|in:upload,s3,server',
      'upload_id': 'string',
      's3_storage_uuid': 'string',
      'path': 'string|max:4096',
      'dump_all': 'boolean',
      'replace_existing': 'boolean',
      'keep_owners': 'boolean',
      'restore_mysql_users': 'boolean',
      'sqlite_database': 'string|max:255',
    };
    validate(
      c.body,
      {
        ...rules,
        ...switch (c.body['source']) {
          'upload' => {'upload_id': 'required|string'},
          's3' => {'s3_storage_uuid': 'required|string', 'path': 'required|string'},
          _ => {'path': 'required|string'},
        },
      },
      allowed: rules.keys,
      plainMessages: true,
    );
    c.requireDeploy(
      'An import runs the dump in the database container, so it needs a token with the deploy permission.',
    );
    final row = <String, Object?>{
      'id': c.store.nextId(),
      'status': 'queued',
      'exit_code': null,
      'output': '',
      'created_at': c.store.now,
      'updated_at': c.store.now,
      'finished_at': null,
      '_database': database['uuid'],
    };
    c.store.imports.add(row);
    void step(int seconds, String status, String output) => c.store.after(Duration(seconds: seconds), () {
      row['status'] = status;
      row['output'] = '${row['output']}$output\n';
      c.store.touch(row);
      if (status == 'finished') {
        row['exit_code'] = 0;
        row['finished_at'] = c.store.now;
      }
    });
    step(1, 'in_progress', 'Copying the dump into the container.');
    step(4, 'in_progress', 'CREATE TABLE\nCOPY 1842');
    step(7, 'finished', 'Import finished.');
    c.audit('api.database.import_started', type: 'database', resource: database);
    final url = '/${c.request.requestedUri.path.substring(1)}/${row['id']}';
    return jsonResponse(
      {'id': row['id'], 'status': 'queued', 'message': 'Database import queued.', 'status_url': url},
      202,
      {'location': url},
    );
  });
  api.get('$path/{activity_id}', (Ctx c) {
    final database = find(c);
    final row = c.store.imports
        .where((row) => '${row['id']}' == c.p('activity_id') && row['_database'] == database['uuid'])
        .firstOrNull;
    if (row == null) c.fail(404, 'Database import not found.');
    return {
      for (final entry in row.entries)
        if (!entry.key.startsWith('_')) entry.key: entry.value,
      if (!c.sensitive) 'output': null,
    };
  });
}
