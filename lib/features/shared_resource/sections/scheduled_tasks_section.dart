import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/app_lock.dart';
import '../../../ui/ui.dart';
import '../data/schedule_time.dart';
import '../data/tasks.dart';
import '../paths.dart';
import '../resource_ref.dart';
import '../widgets/schedule_field.dart';
import '../widgets/task_fields.dart';

/// Commands that run on a schedule in a container. Databases don't have them.
class ScheduledTasksSection extends ConsumerWidget {
  const ScheduledTasksSection(this.resource, {super.key});
  final ResourceRef resource;

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final repository = ref.read(taskRepositoryProvider);
    final lock = ref.read(appLockProvider.notifier);
    final ok = await showFormSheet(
      context,
      title: 'New scheduled task',
      saveLabel: 'Add',
      changesOnly: false,
      initial: {'timeout': 300, 'use_shell': true, 'enabled': true, ...timeValues(null)},
      fields: [
        ...taskFields(resource),
        const FieldSpec('enabled', 'On', kind: FieldKind.toggle),
      ],
      onSave: (v) async {
        // A task runs any command in the container, like a terminal does.
        if (!await lock.confirm('Add a scheduled task')) throw const FormatException('Nothing was added.');
        await repository.create(resource, withSchedule(v));
      },
    );
    if (!ok || !context.mounted) return;
    ref.invalidate(tasksProvider(resource));
    toast(context, 'Task added', tone: Tone.success);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (resource.kind == ResourceKind.database) return const SizedBox.shrink();
    final value = ref.watch(tasksProvider(resource));
    return AppSection(
      title: 'Scheduled tasks',
      padded: false,
      actions: [if (value.hasValue) AppButton('Add', icon: LucideIcons.plus, onPressed: () => _add(context, ref))],
      child: AsyncView(
        value: value,
        onRetry: () => ref.invalidate(tasksProvider(resource)),
        isEmpty: (t) => t.isEmpty,
        empty: const EmptyState(
          icon: LucideIcons.calendarClock,
          title: 'No scheduled tasks',
          text: 'Add one to run a command in a container on a schedule.',
        ),
        data: (tasks) => AppRows(
          children: [
            for (final t in tasks)
              AppRow(
                title: t.name,
                subtitle: Text([describeSchedule(t.frequency), if (t.failures > 0) 'Failing'].join(' · ')),
                trailing: StatusBadge.text(
                  t.enabled ? 'On' : 'Off',
                  !t.enabled
                      ? Tone.neutral
                      : t.failures > 0
                      ? Tone.warning
                      : Tone.success,
                  small: true,
                ),
                onTap: () => context.push(taskPath(resource, t.uuid)),
              ),
          ],
        ),
      ),
    );
  }
}
