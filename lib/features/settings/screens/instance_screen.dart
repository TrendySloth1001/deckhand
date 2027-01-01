import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/app_lock.dart';
import '../../../core/auth/session.dart';
import '../../../ui/ui.dart';
import '../data/instance.dart';
import '../data/website.dart';

/// The MCP server and the API itself. Coolify's API can change them, but not say how they are set.
class InstanceScreen extends ConsumerWidget {
  const InstanceScreen({super.key});

  Future<void> _mcp(BuildContext context, WidgetRef ref, {required bool on}) async {
    final ok = await confirmAction(
      context,
      title: on ? 'Turn on the MCP server?' : 'Turn off the MCP server?',
      text: on
          ? 'AI tools with an API token can then connect to this Coolify.'
          : 'AI tools can no longer connect to this Coolify.',
      button: on ? 'Turn on' : 'Turn off',
    );
    if (ok == null || !context.mounted) return;
    await runAction(
      context,
      () => ref.read(instanceRepositoryProvider).setMcp(on: on),
      done: on ? 'MCP server is on' : 'MCP server is off',
    );
  }

  Future<void> _disableApi(BuildContext context, WidgetRef ref) async {
    final name = ref.read(sessionProvider).value?.active?.name;
    if (name == null) return;
    final ok = await confirmAction(
      context,
      title: 'Turn off the API?',
      text:
          'Deckhand and everything else that uses the API stops working at once, for every team. '
          'You can only turn it on again on the website, under Settings, Advanced.',
      button: 'Turn off',
      danger: true,
      typeToConfirm: name,
    );
    if (ok == null || !await ref.read(appLockProvider.notifier).confirm('Turn off the API') || !context.mounted) return;
    await runAction(
      context,
      ref.read(instanceRepositoryProvider).disableApi,
      done: 'The API is off. Turn it on again on the website.',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    title: 'API and MCP',
    narrow: true,
    children: [
      Text('For the whole Coolify. Only admins of the root team can change this.', style: context.t.dim),
      AppSection(
        title: 'MCP server',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Lets AI tools work with this Coolify. The API doesn't say whether it is on now; the website does.",
              style: context.t.dim,
            ),
            const SizedBox(height: Gap.s),
            Wrap(
              spacing: Gap.s,
              children: [
                AppButton('Turn on', onPressed: () => _mcp(context, ref, on: true)),
                AppButton('Turn off', onPressed: () => _mcp(context, ref, on: false)),
                AppButton(
                  'Open the website',
                  kind: ButtonKind.ghost,
                  icon: LucideIcons.externalLink,
                  onPressed: () => openWebsite(context, ref, Website.advanced),
                ),
              ],
            ),
          ],
        ),
      ),
      DangerZone(
        title: 'Turn off the API',
        text: 'This app stops working with this Coolify until you turn the API on again on the website.',
        action: AppButton('Turn off the API', kind: ButtonKind.danger, onPressed: () => _disableApi(context, ref)),
      ),
    ],
  );
}
