import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/app_lock.dart';
import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/tasks.dart';
import '../resource_ref.dart';
import '../widgets/common.dart';
import '../widgets/runs_pager.dart';
import '../widgets/schedule_field.dart';
import '../widgets/task_fields.dart';

class TaskScreen extends ConsumerStatefulWidget {
  const TaskScreen(this.resource, this.uuid, {super.key});
  final ResourceRef resource;
  final String uuid;
  @override
  ConsumerState<TaskScreen> createState() => _TaskScreenState();
}

class _TaskScreenState extends ConsumerState<TaskScreen> {
  static const _pageSize = 20;
  late final _key = TaskKey(widget.resource, widget.uuid);
  int _page = 1;

  void _reload() => ref.invalidate(tasksProvider(widget.resource));

  Future<bool> _confirm(String reason) => ref.read(appLockProvider.notifier).confirm(reason);

  Future<void> _run(ScheduledTask t) async {
    final repository = ref.read(taskRepositoryProvider);
    if (!await _confirm('Run ${t.name}') || !mounted) return;
    if (!await runAction(context, () => repository.run(_key), done: 'Task started') || !mounted) return;
    setState(() => _page = 1);
    // Coolify writes the run down when its worker picks it up, a moment later.
    await Future<void>.delayed(const Duration(seconds: 1));
    if (mounted) ref.invalidate(taskRunsProvider(_key));
  }

  Future<void> _toggle(ScheduledTask t) async {
    final repository = ref.read(taskRepositoryProvider);
    // Turned on, its command runs again by itself.
    if (!t.enabled && (!await _confirm('Turn on ${t.name}') || !mounted)) return;
    await runAction(
      context,
      () => repository.update(_key, {'enabled': !t.enabled}),
      done: t.enabled ? 'Turned off' : 'Turned on',
    );
    if (mounted) _reload();
  }

  Future<void> _save(ScheduledTask t, Map<String, Object?> values) async {
    final changes = withSchedule(values, current: t.frequency);
    if (changes.isEmpty) return;
    final repository = ref.read(taskRepositoryProvider);
    if (changes.keys.any(const {'command', 'container', 'use_shell'}.contains) &&
        !await _confirm('Change what ${t.name} runs')) {
      throw const FormatException('Not saved.');
    }
    await repository.update(_key, changes);
    if (mounted) _reload();
  }

  Future<void> _delete(ScheduledTask t) async {
    final repository = ref.read(taskRepositoryProvider);
    final ok = await confirmDelete(
      context,
      ref,
      title: 'Delete this task?',
      text: 'The task and its history are deleted. This cannot be undone.',
      name: t.name,
    );
    if (ok == null || !mounted) return;
    if (!await runAction(context, () => repository.delete(_key), done: 'Task deleted') || !mounted) return;
    _reload();
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final provider = tasksProvider(widget.resource);
    final value = ref.watch(provider);
    final task = value.value?.where((t) => t.uuid == widget.uuid).firstOrNull;
    return AppPage(
      title: task?.name ?? 'Scheduled task',
      subtitle: task == null
          ? null
          : StatusBadge.text(task.enabled ? 'On' : 'Off', task.enabled ? Tone.success : Tone.neutral, small: true),
      narrow: true,
      onRefresh: () {
        ref.invalidate(taskRunsProvider(_key));
        return ref.refresh(provider.future);
      },
      bottomBar: task == null
          ? null
          : ActionBar(
              buttons: [
                AppButton(task.enabled ? 'Turn off' : 'Turn on', expand: true, onPressed: () => _toggle(task)),
                AppButton('Run now', expand: true, kind: ButtonKind.primary, onPressed: () => _run(task)),
              ],
            ),
      children: [
        AsyncView(
          value: value,
          onRetry: _reload,
          data: (_) => task == null
              ? const EmptyState(icon: LucideIcons.searchX, title: 'This task is gone')
              : SectionColumn([
                  if (task.disabledReason != null)
                    Callout(task.disabledReason!, title: 'Coolify turned this task off', tone: Tone.warning),
                  EditableSection(
                    title: 'Configuration',
                    fields: taskFields(widget.resource, task: task),
                    values: {...task.values, ...timeValues(task.frequency)},
                    onSave: (v) => _save(task, v),
                  ),
                  _runs(),
                  DangerZone(
                    title: 'Delete task',
                    text: 'Its history is deleted too.',
                    action: AppButton('Delete task', kind: ButtonKind.danger, onPressed: () => _delete(task)),
                  ),
                ]),
        ),
      ],
    );
  }

  Widget _runs() => AppSection(
    title: 'Runs',
    padded: false,
    child: AsyncView(
      value: ref.watch(taskRunsProvider(_key)),
      loading: const SkeletonList(rows: 3),
      onRetry: () => ref.invalidate(taskRunsProvider(_key)),
      isEmpty: (r) => r.isEmpty,
      empty: const EmptyState(icon: LucideIcons.history, title: 'Not run yet'),
      data: (runs) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppRows(
            children: [
              for (final r in runs.skip((_page - 1) * _pageSize).take(_pageSize))
                AppRow(
                  title: dateTime(r.startedAt),
                  subtitle: r.took == null && r.retries == 0
                      ? null
                      : Text(
                          [
                            if (r.took != null) duration(r.took),
                            if (r.retries > 0) count(r.retries, 'retry', 'retries'),
                          ].join(' · '),
                        ),
                  trailing: StatusBadge(r.status, small: true),
                  onTap: () => _open(r),
                ),
            ],
          ),
          RunsPager(page: _page, pages: (runs.length / _pageSize).ceil(), onPage: (p) => setState(() => _page = p)),
        ],
      ),
    ),
  );

  Future<void> _open(TaskRun r) async {
    // A command can print passwords, for example every variable of the container.
    if (r.message != null && (!await _confirm('Show what the task printed') || !mounted)) return;
    await showAppSheet<void>(
      context,
      builder: (_) => SheetBody(
        title: dateTime(r.startedAt),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Gap.m,
          children: [
            StatusBadge(r.status),
            if (r.messageHidden)
              Text('The output is hidden. Reading it needs the read:sensitive permission.', style: context.t.dim)
            else if (r.message == null)
              Text(r.status.changing ? 'No output yet.' : 'The command printed nothing.', style: context.t.dim)
            else
              CodeView(r.message!, secret: true),
          ],
        ),
      ),
    );
  }
}
