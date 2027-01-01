import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../ui/ui.dart';
import '../../data/application.dart';
import '../../data/repository.dart';
import '../../widgets/app_actions.dart';
import 'advanced.dart';
import 'build.dart';
import 'container.dart';
import 'domains.dart';
import 'general.dart';
import 'health.dart';
import 'limits.dart';
import 'settings_index.dart';
import 'source.dart';
import 'swarm.dart';
import 'webhooks.dart';

/// One page of an application's settings.
class ApplicationSettingsScreen extends ConsumerWidget {
  const ApplicationSettingsScreen(this.uuid, this.section, {super.key});
  final String uuid, section;

  static List<Widget> _sections(AppInfo app, String id) => switch (id) {
    'general' => generalSettings(app),
    'domains' => domainSettings(app),
    'build' => buildSettings(app),
    'source' => [SourceSettings(app)],
    'container' => containerSettings(app),
    'health' => healthSettings(app),
    'limits' => limitSettings(app),
    'advanced' => advancedSettings(app),
    'webhooks' => [WebhookSettings(app)],
    'swarm' => swarmSettings(app),
    _ => const [],
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(applicationProvider(uuid));
    final app = value.value;
    final page = app == null
        ? null
        : settingsPagesFor(
            app,
            swarm: section == 'swarm' || onSwarm(ref, app),
          ).where((p) => p.id == section).firstOrNull;
    return AppPage(
      title: page?.title ?? 'Settings',
      subtitle: app == null ? null : Text(app.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      narrow: true,
      onRefresh: () async {
        try {
          final _ = await ref.refresh(applicationProvider(uuid).future);
        } catch (_) {
          // The page itself shows the error.
        }
      },
      bottomBar: app != null && RedeployNotice.needed(ref, uuid)
          // The bar would otherwise take the height of the whole page.
          ? IntrinsicHeight(child: RedeployNotice(app))
          : null,
      notices: [
        if (app == null || value.hasError)
          AsyncView(
            value: value,
            onRetry: () => ref.invalidate(applicationProvider(uuid)),
            data: (_) => const SizedBox(),
          ),
      ],
      children: [
        if (app != null && page == null)
          const EmptyState(
            icon: LucideIcons.settings,
            title: 'Not used here',
            text: 'These settings do not apply to this build type.',
          ),
        if (app != null && page != null) ..._sections(app, section),
      ],
    );
  }
}
