import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/action_log.dart';
import '../widgets/look.dart';

class ActionLogScreen extends ConsumerWidget {
  const ActionLogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final log = ref.watch(actionLogProvider).value ?? const <LoggedAction>[];
    return AppPage(
      title: 'What Ask did',
      narrow: true,
      children: [
        if (log.isEmpty)
          const AppSection(
            child: EmptyState(
              icon: LucideIcons.listChecks,
              title: 'Nothing yet',
              text: 'Every action and command shows up here, also the ones that failed.',
            ),
          )
        else
          AppSection(
            title: 'Newest first',
            subtitle: 'The last ${ActionLog.most}, kept only on this phone',
            padded: false,
            child: AppRows(
              children: [
                for (final a in log)
                  AppRow(
                    leading: TintIcon(
                      a.ok ? LucideIcons.check : LucideIcons.circleSlash,
                      color: (a.ok ? Tone.success : Tone.warning).of(context.c),
                    ),
                    title: a.what,
                    subtitle: Text('${a.result}\n${dateTime(a.at)}'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
