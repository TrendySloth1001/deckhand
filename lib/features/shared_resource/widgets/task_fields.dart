import '../../../ui/ui.dart';
import '../data/tasks.dart';
import '../resource_ref.dart';
import 'schedule_field.dart';

List<FieldSpec> taskFields(ResourceRef resource, {ScheduledTask? task}) {
  final hidden = task?.commandHidden ?? false;
  return [
    const FieldSpec('name', 'Name', required: true, hint: 'Database cleanup'),
    FieldSpec(
      'command',
      'Command',
      kind: FieldKind.code,
      required: !hidden,
      hint: 'php artisan schedule:run',
      emptyText: hidden ? 'Hidden. Reading it needs the read:sensitive permission.' : 'Not set',
      help: hidden ? 'Leave empty to keep the current command.' : null,
    ),
    ...timeFields("the server's timezone", current: task?.frequency),
    FieldSpec(
      'container',
      resource.kind == ResourceKind.service ? 'Part of the service' : 'Container',
      help: 'Leave empty when there is only one container.',
      emptyText: 'The only one',
    ),
    FieldSpec(
      'timeout',
      'Timeout',
      kind: FieldKind.number,
      help: 'The longest a run may take, in seconds.',
      display: (v) => v == null ? 'Not set' : '$v seconds',
      validate: (v) => v is num && v >= 1 && v <= 36000 ? null : 'Use 1 to 36000 seconds.',
    ),
    const FieldSpec(
      'use_shell',
      'Run in a shell',
      kind: FieldKind.toggle,
      help: 'Lets the command use variables, pipes and redirects. Turn it off for images without a shell.',
    ),
  ];
}
