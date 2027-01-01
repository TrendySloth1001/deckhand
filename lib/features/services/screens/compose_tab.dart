import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/app_lock.dart';
import '../../../ui/ui.dart';
import '../data/repository.dart';
import '../data/service.dart';
import '../widgets/secret_code.dart';

class ServiceComposeTab extends ConsumerStatefulWidget {
  const ServiceComposeTab(this.service, {super.key});
  final Service service;

  @override
  ConsumerState<ServiceComposeTab> createState() => _ServiceComposeTabState();
}

class _ServiceComposeTabState extends ConsumerState<ServiceComposeTab> {
  bool _generated = false;

  Future<void> _edit(String source) async {
    if (!await ref.read(appLockProvider.notifier).confirm('Edit the compose file') || !mounted) return;
    final ok = await showFormSheet(
      context,
      title: 'Edit compose file',
      subtitle: 'Volume names get the service id in front when you save.',
      fields: const [
        FieldSpec('docker_compose_raw', 'Compose file', kind: FieldKind.code, required: true),
        FieldSpec(
          'instant_deploy',
          'Deploy after saving',
          kind: FieldKind.toggle,
          help: 'Otherwise the change is used the next time the service starts.',
        ),
      ],
      initial: {'docker_compose_raw': source},
      onSave: (v) => ref.read(servicesProvider).update(widget.service.uuid, v),
    );
    if (!ok || !mounted) return;
    reloadService(ref, widget.service.uuid);
    toast(context, 'Compose file saved', tone: Tone.success);
  }

  @override
  Widget build(BuildContext context) {
    final raw = widget.service.composeRaw, generated = widget.service.composeGenerated;
    if (raw == null && generated == null) {
      final hidden = !widget.service.json.containsKey('docker_compose_raw');
      return AppSection(
        title: 'Compose file',
        child: EmptyState(
          icon: hidden ? LucideIcons.lock : LucideIcons.fileCode,
          title: hidden ? 'Hidden from this token' : 'No compose file',
          text: hidden
              ? 'The compose file can contain passwords. Use a token with the read:sensitive permission to see and edit it.'
              : 'Coolify has no compose file for this service.',
        ),
      );
    }
    final both = raw != null && generated != null;
    final showGenerated = raw == null || both && _generated;
    return AppSection(
      title: 'Compose file',
      subtitle: showGenerated ? 'What Coolify runs, made from the source.' : 'The file as it was written.',
      actions: [if (raw != null) AppButton('Edit', icon: LucideIcons.pencil, onPressed: () => _edit(raw))],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (both) ...[
            AppSegmented(
              options: const [Option(false, 'Source'), Option(true, 'Generated')],
              value: _generated,
              onChanged: (v) => setState(() => _generated = v),
            ),
            const SizedBox(height: Gap.m),
          ],
          SecretCode(showGenerated ? generated! : raw, name: 'compose file'),
        ],
      ),
    );
  }
}
