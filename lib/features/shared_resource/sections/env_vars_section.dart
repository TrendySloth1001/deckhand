import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/ui.dart';
import '../data/envs.dart';
import '../resource_ref.dart';
import '../widgets/common.dart';
import '../widgets/env_bulk_sheet.dart';
import '../widgets/env_form.dart';
import '../widgets/env_row.dart';
import '../widgets/shared_env_picker.dart';
import 'secret_manager_section.dart';

/// Environment variables, and the secret manager they can come from.
class EnvVarsSection extends ConsumerStatefulWidget {
  const EnvVarsSection(this.resource, {super.key});
  final ResourceRef resource;
  @override
  ConsumerState<EnvVarsSection> createState() => _EnvVarsSectionState();
}

class _EnvVarsSectionState extends ConsumerState<EnvVarsSection> {
  bool _preview = false;

  Future<void> _add(EnvScope scope) => showActions(
    context,
    title: 'Add a variable',
    actions: [
      SheetAction('New variable', LucideIcons.plus, () => addEnv(context, ref, scope, preview: _preview)),
      SheetAction(
        'Use a shared variable',
        LucideIcons.link,
        help: 'From the team, project, environment or server.',
        () async {
          final picked = await pickSharedEnv(context, ref, widget.resource);
          if (picked == null || !mounted) return;
          await addEnv(context, ref, scope, preview: _preview, key: picked.key, value: picked.reference);
        },
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final scope = EnvScope.resource(widget.resource);
    final value = ref.watch(envsProvider(scope));
    final all = value.value;
    final shown = [
      for (final e in all ?? const <EnvVar>[])
        if (!scope.application || e.preview == _preview) e,
    ];
    return SectionColumn([
      AppSection(
        title: 'Environment variables',
        padded: false,
        actions: [if (all != null) AppButton('Add', icon: LucideIcons.plus, onPressed: () => _add(scope))],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (scope.application)
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.m, Gap.m, Gap.m, Gap.xs),
                child: AppSegmented<bool>(
                  options: const [Option(false, 'Production'), Option(true, 'Preview')],
                  value: _preview,
                  onChanged: (v) => setState(() => _preview = v),
                ),
              ),
            if (all != null)
              ButtonWrap([
                AppButton(
                  'Edit as text',
                  icon: LucideIcons.fileText,
                  onPressed: () => editEnvsAsText(context, ref, scope, shown, preview: _preview),
                ),
              ]),
            AsyncView(
              value: value,
              onRetry: () => ref.invalidate(envsProvider(scope)),
              data: (_) => EnvList(
                key: ValueKey(_preview),
                scope: scope,
                envs: shown,
                empty: EmptyState(
                  icon: LucideIcons.variable,
                  title: _preview ? 'No preview variables' : 'No environment variables',
                  text: _preview
                      ? 'Preview deployments use these instead of the production ones.'
                      : 'Add the first one with the Add button.',
                ),
              ),
            ),
          ],
        ),
      ),
      SecretManagerSection(widget.resource),
    ]);
  }
}
