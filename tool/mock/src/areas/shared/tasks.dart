import '../../core/api.dart';
import '../../core/serialize.dart';
import '../../core/store.dart';
import '../../core/validate.dart';
import '../../data/factories.dart';
import '../lookup.dart';

const _fields = {
  'name': 'string|max:255',
  'command': 'string',
  'frequency': 'string|cron',
  'container': 'string|nullable',
  'timeout': 'integer|min:1|max:36000',
  'use_shell': 'boolean',
  'enabled': 'boolean',
};

/// Scheduled tasks of applications and services.
void registerTasks(Api api) {
  for (final kind in [Kind.application, Kind.service]) {
    final path = '/${kind.path}/{uuid}/scheduled-tasks';
    List<Row> listOf(Row resource) => resource['_tasks']! as List<Row>;
    Row find(Ctx c, Row resource) =>
        c.store.find(listOf(resource), c.p('task_uuid')) ?? c.fail(404, 'Scheduled task not found.');
    Row json(Ctx c, Row task) => clean(task, hide: ['id', if (!c.sensitive) 'command']);
    void checkEnabled(Ctx c, bool enabled) {
      if (enabled) {
        c.requireDeploy(
          'An enabled scheduled task runs commands in the resource containers, so it needs a token with the deploy permission.',
        );
      }
    }

    api.get(path, (c) => [for (final task in listOf(findResource(c, kind))) json(c, task)]);
    api.post(path, (c) {
      final resource = findResource(c, kind);
      c.requireJson();
      validate(c.body, {
        ..._fields,
        for (final field in ['name', 'command', 'frequency']) field: 'required|${_fields[field]}',
      }, allowed: _fields.keys);
      checkEnabled(c, c.boolean('enabled', true));
      final task = newTask(
        c.store,
        name: '${c.body['name']}',
        command: '${c.body['command']}',
        frequency: '${c.body['frequency']}',
        container: c.body['container'] as String?,
        timeout: c.body['timeout'] as int? ?? 300,
        useShell: c.boolean('use_shell', true),
        enabled: c.boolean('enabled', true),
      );
      listOf(resource).add(task);
      c.audit('api.scheduled_task.created', type: kind.name, resource: resource);
      return c.json(json(c, task), 201);
    });
    api.patch('$path/{task_uuid}', (c) {
      final resource = findResource(c, kind);
      c.requireJson();
      validate(c.body, _fields, allowed: _fields.keys);
      final task = find(c, resource);
      checkEnabled(c, c.boolean('enabled', task['enabled'] == true));
      task.addAll(c.body);
      c.store.touch(task);
      c.audit('api.scheduled_task.updated', type: kind.name, resource: resource);
      return json(c, task);
    });
    api.delete('$path/{task_uuid}', (c) {
      final resource = findResource(c, kind);
      listOf(resource).remove(find(c, resource));
      c.audit('api.scheduled_task.deleted', type: kind.name, resource: resource);
      return {'message': 'Scheduled task deleted.'};
    });
    api.get(
      '$path/{task_uuid}/executions',
      (c) => [
        for (final row in find(c, findResource(c, kind))['_executions']! as List<Row>)
          clean(row, hide: [if (!c.sensitive) 'message']),
      ],
    );
    api.post('$path/{task_uuid}/execute', (c) {
      final resource = findResource(c, kind);
      final task = find(c, resource);
      final execution = newTaskExecution(c.store, at: DateTime.now(), status: 'running');
      (task['_executions']! as List<Row>).insert(0, execution);
      c.store.after(const Duration(seconds: 3), () {
        final running = statusOf(resource).startsWith('running');
        execution.addAll({
          'status': running ? 'success' : 'failed',
          'message': running ? 'Done.' : 'No container is running for this resource.',
          'duration': 2.9,
          'finished_at': c.store.now,
          'updated_at': c.store.now,
        });
      });
      c.audit('api.scheduled_task.executed', type: kind.name, resource: resource);
      return {'message': 'Scheduled task execution queued.'};
    });
  }
}
