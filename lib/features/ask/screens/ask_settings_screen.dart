import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/claude.dart';
import '../data/settings.dart';
import '../routes.dart';
import '../widgets/look.dart';
import '../widgets/setup.dart';

class AskSettingsScreen extends ConsumerWidget {
  const AskSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = ref.watch(askKeyProvider).value, s = ref.watch(askSettingsProvider), used = ref.watch(askUsageProvider);
    final out = ref.watch(leftOutProvider), names = ref.watch(resourcesOnceProvider).value ?? const {};
    final powers = ref.watch(askPowersProvider).length;
    return AppPage(
      title: 'Ask settings',
      narrow: true,
      children: [
        AppSection(
          title: 'Controls',
          padded: false,
          child: AppRows(
            children: [
              AppRow(
                leading: const TintIcon(LucideIcons.shieldCheck),
                title: 'What Ask may do',
                subtitle: Text(powers == 0 ? 'Only reads. Everything else is off.' : '$powers turned on, with your OK'),
                onTap: () => context.push(AskPaths.controls),
              ),
              AppRow(
                leading: const TintIcon(LucideIcons.listChecks),
                title: 'What Ask did',
                subtitle: const Text('Every action after your OK'),
                onTap: () => context.push(AskPaths.log),
              ),
            ],
          ),
        ),
        AppSection(
          title: 'Claude API key',
          actions: [AppButton(key == null ? 'Add' : 'Replace', onPressed: () => editKey(context, ref))],
          padded: false,
          child: AppRows(
            children: [
              FactRow(
                LucideIcons.keyRound,
                'Key',
                key == null ? 'Not added' : 'Saved, ends in ${key.substring(key.length - 4)}',
              ),
              if (key != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: AppButton(
                    'Remove key',
                    icon: LucideIcons.trash2,
                    kind: ButtonKind.danger,
                    expand: true,
                    onPressed: () => removeKey(context, ref),
                  ),
                ),
            ],
          ),
        ),
        AppSection(
          title: 'Model and limit',
          actions: [AppButton('Edit', onPressed: () => _edit(context, ref, s))],
          padded: false,
          child: AppRows(
            children: [
              FactRow(LucideIcons.cpu, 'Model', s.model.label),
              FactRow(LucideIcons.gauge, 'Questions a day', 'Up to ${s.daily}'),
            ],
          ),
        ),
        AppSection(
          title: 'Left out',
          subtitle: 'Never read and never sent',
          actions: [AppButton('Edit', onPressed: () => editLeftOut(context, ref))],
          padded: false,
          child: AppRows(
            children: [
              if (out == null)
                const FactRow(LucideIcons.ban, 'Nothing chosen yet', 'Ask waits for this')
              else if (out.isEmpty)
                const FactRow(LucideIcons.ban, 'Left out', 'Nothing')
              else
                for (final u in out) FactRow(LucideIcons.ban, names[u]?.name ?? 'No longer there', 'Never read'),
            ],
          ),
        ),
        AppSection(
          title: 'Used from this phone',
          padded: false,
          child: AppRows(
            children: [
              FactRow(LucideIcons.calendar, 'Today', count(used.today, 'question')),
              FactRow(LucideIcons.chartColumn, 'This month', count(used.month, 'question')),
              FactRow(LucideIcons.coins, 'Cost this month', 'About ${dollars(used.cost)}'),
            ],
          ),
        ),
        Text(
          'The cost is an estimate. The real bill, and a monthly spending limit, are in the Claude Console. '
          'If Claude declines a question on Opus or Sonnet, another Claude model may answer it instead.',
          style: context.t.caption,
        ),
      ],
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, AskSettings s) => showFormSheet(
    context,
    title: 'Model and limit',
    fields: [
      FieldSpec(
        'model',
        'Model',
        kind: FieldKind.select,
        required: true,
        options: [for (final m in claudeModels) Option(m.id, m.label, help: m.help)],
        help: 'A change starts open questions over.',
      ),
      FieldSpec(
        'daily',
        'Questions a day',
        kind: FieldKind.number,
        required: true,
        validate: (v) => v is int && v >= 1 && v <= AskSettingsController.most
            ? null
            : 'Choose a whole number from 1 to ${AskSettingsController.most}.',
      ),
    ],
    initial: {'model': s.model.id, 'daily': s.daily},
    onSave: (v) =>
        ref.read(askSettingsProvider.notifier).save(model: v['model'] as String?, daily: (v['daily'] as num?)?.toInt()),
  );
}
