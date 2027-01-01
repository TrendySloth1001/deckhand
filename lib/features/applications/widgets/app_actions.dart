import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/application.dart';
import '../data/deployments.dart';
import '../data/repository.dart';
import 'links.dart';

/// What can be done with a whole application. Each of them asks, runs and says how it went.
class AppActions {
  const AppActions(this.context, this.ref, this.app);
  final BuildContext context;
  final WidgetRef ref;
  final AppInfo app;

  ApplicationRepository get _repo => ref.read(applicationRepositoryProvider);

  void _reload() {
    ref.invalidate(applicationProvider(app.uuid));
    ref.invalidate(appDeploymentsProvider);
  }

  Future<void> _queue(Future<Queued> Function() send, {bool clearsNotice = true}) async {
    final needed = ref.read(redeployNeededProvider.notifier);
    Queued? said;
    final ok = await runAction(context, () async => said = await send());
    if (!ok) return;
    if (clearsNotice) needed.clear(app.uuid);
    if (!context.mounted) return;
    _reload();
    toast(context, said!.message);
    if (said!.deployment case final id?) context.push(Routes.deployment(id));
  }

  Future<void> deploy({bool force = false}) => _queue(() => _repo.deploy(app.uuid, force: force));

  /// Starts the image that was built last, without building again.
  Future<void> start() => _queue(() => _repo.restart(app.uuid), clearsNotice: false);

  Future<void> restart() async {
    final ok = await confirmAction(
      context,
      title: 'Restart ${app.name}?',
      text:
          'The container is replaced without building again. It gets the current variables, ports, mounts and labels.',
      button: 'Restart',
    );
    if (ok != null && context.mounted) await _queue(() => _repo.restart(app.uuid), clearsNotice: false);
  }

  Future<void> stop() async {
    final ok = await confirmAction(
      context,
      title: 'Stop ${app.name}?',
      text: 'It goes offline until you start it again. Data that is not in a volume is lost.',
      button: 'Stop',
      danger: true,
      options: const [
        ConfirmOption(
          'cleanup',
          'Clean up Docker',
          initial: true,
          help: 'Removes unused containers, images and networks.',
        ),
      ],
    );
    if (ok == null || !context.mounted) return;
    if (await runAction(context, () => _repo.stop(app.uuid, cleanUp: ok.contains('cleanup')), done: 'Stopping') &&
        context.mounted) {
      _reload();
    }
  }

  Future<void> rollBack(String commit, String name) async {
    final ok = await confirmAction(
      context,
      title: 'Roll back to $name?',
      text: 'Coolify deploys that version again. Settings and data stay as they are now.',
      button: 'Roll back',
    );
    if (ok != null && context.mounted) await _queue(() => _repo.rollback(app.uuid, commit), clearsNotice: false);
  }

  bool get _running => ResourceStatus.parse(app.status).running || ResourceStatus.parse(app.status).changing;

  Future<void> menu() => showActions(
    context,
    title: app.name,
    actions: [
      if (app.allDomains.isNotEmpty)
        SheetAction('Open in the browser', LucideIcons.externalLink, () => openOneOf(context, app.allDomains)),
      SheetAction('Deploy', LucideIcons.rocket, deploy),
      SheetAction(
        'Deploy without cache',
        LucideIcons.hammer,
        () => deploy(force: true),
        help: 'Builds everything again. Slower.',
      ),
      if (_running) ...[
        SheetAction('Restart', LucideIcons.rotateCw, restart),
        SheetAction('Stop', LucideIcons.square, stop, danger: true),
      ] else
        SheetAction('Start', LucideIcons.play, start, help: 'Uses the image that was built last.'),
    ],
  );

  /// The pinned buttons. With very large text on a phone only two fit, and the rest are in the menu.
  Widget bar() {
    final cramped = MediaQuery.sizeOf(context).width < 480 && MediaQuery.textScalerOf(context).scale(10) > 13;
    final buttons = [
      AppButton('Deploy', kind: ButtonKind.primary, expand: true, onPressed: deploy),
      if (cramped)
        AppButton('More', expand: true, onPressed: menu)
      else if (_running) ...[
        AppButton('Restart', expand: true, onPressed: restart),
        AppButton('Stop', kind: ButtonKind.danger, expand: true, onPressed: stop),
      ] else
        AppButton('Start', expand: true, onPressed: start),
    ];
    return ActionBar(buttons: buttons);
  }
}

/// Shown after settings were saved, until the application is deployed.
class RedeployNotice extends ConsumerWidget {
  const RedeployNotice(this.app, {super.key});
  final AppInfo app;

  static bool needed(WidgetRef ref, String uuid) => ref.watch(redeployNeededProvider.select((s) => s.contains(uuid)));

  @override
  Widget build(BuildContext context, WidgetRef ref) => Callout(
    'Your changes are saved. Redeploy to use them.',
    tone: Tone.warning,
    action: AppButton('Redeploy', onPressed: () => AppActions(context, ref, app).deploy()),
  );
}
