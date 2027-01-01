import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/ui.dart';
import '../data/repository.dart';
import '../data/service.dart';
import 'stack.dart';

/// The pinned buttons: Start, or Restart and Stop. Everything else is in the menu at the top.
Widget _bar({
  required bool up,
  required Future<void> Function() start,
  required Future<void> Function() restart,
  required Future<void> Function() stop,
}) => ActionBar(
  buttons: up
      ? [
          AppButton('Restart', expand: true, onPressed: restart),
          AppButton('Stop', kind: ButtonKind.danger, expand: true, onPressed: stop),
        ]
      : [AppButton('Start', kind: ButtonKind.primary, expand: true, onPressed: start)],
);

/// The button at the top right that opens the menu.
class MoreButton extends StatelessWidget {
  const MoreButton(this.onPressed, {super.key});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) =>
      AppIconButton(LucideIcons.ellipsisVertical, label: 'More actions', onPressed: onPressed);
}

/// What can be done with the whole service. Each of them asks, runs and says how it went.
class ServiceActions {
  const ServiceActions(this.context, this.ref, this.service);
  final BuildContext context;
  final WidgetRef ref;
  final Service service;

  ServicesRepository get _repo => ref.read(servicesProvider);

  Future<void> _run(Future<void> Function() action, String done) async {
    if (!context.mounted) return;
    await runAction(context, action, done: done);
    if (context.mounted) reloadService(ref, service.uuid);
  }

  Future<void> start() => _run(() => _repo.start(service.uuid), 'Starting');

  Future<void> restart({bool pull = false}) async {
    final ok = await confirmAction(
      context,
      title: pull ? 'Pull latest images and restart?' : 'Restart ${service.name}?',
      text: pull
          ? 'Coolify downloads the newest images, then stops and starts every part. The service is not available meanwhile.'
          : 'Every part stops and starts again. The service is not available meanwhile.',
      button: 'Restart',
    );
    if (ok != null) await _run(() => _repo.restart(service.uuid, pull: pull), 'Restarting');
  }

  Future<void> stop() async {
    final ok = await confirmAction(
      context,
      title: 'Stop ${service.name}?',
      text: 'Every part stops and its containers are removed. Data that is not in a volume is lost.',
      button: 'Stop',
      danger: true,
      options: const [
        ConfirmOption(
          'cleanup',
          'Clean up Docker',
          initial: true,
          help: 'Removes unused images and build cache if the disk is nearly full.',
        ),
      ],
    );
    if (ok != null) await _run(() => _repo.stop(service.uuid, cleanUp: ok.contains('cleanup')), 'Stopping');
  }

  Widget bar() =>
      _bar(up: service.status.running || service.status.changing, start: start, restart: restart, stop: stop);

  Future<void> menu() => showActions(
    context,
    title: service.name,
    actions: [
      if (service.links.isNotEmpty)
        SheetAction('Open in the browser', LucideIcons.externalLink, () => openOneOf(context, service.links)),
      if (service.isDegraded)
        SheetAction(
          'Start stopped parts',
          LucideIcons.play,
          start,
          help: 'Runs the compose file again without stopping what already runs.',
        ),
      SheetAction(
        'Pull latest images and restart',
        LucideIcons.refreshCw,
        () => restart(pull: true),
        help: 'Updates images that use a moving tag such as latest.',
      ),
    ],
  );
}

/// The same for one part.
class PartActions {
  const PartActions(this.context, this.ref, this.part);
  final BuildContext context;
  final WidgetRef ref;
  final ServicePart part;

  ServicesRepository get _repo => ref.read(servicesProvider);
  static const _gap = 'It is not available meanwhile. The other parts keep running.';

  Future<void> _run(Future<void> Function() action, String done) async {
    if (!context.mounted) return;
    await runAction(context, action, done: done);
    if (context.mounted) reloadService(ref, part.key.service);
  }

  Future<void> _ask(
    String verb,
    Future<void> Function() action,
    String done, {
    String? title,
    String text = _gap,
  }) async {
    final ok = await confirmAction(
      context,
      title: title ?? '$verb ${part.name}?',
      text: text,
      button: verb,
      danger: verb == 'Stop',
    );
    if (ok != null) await _run(action, done);
  }

  Widget bar() => _bar(
    up: part.status.running || part.status.changing,
    start: () => _run(() => _repo.startPart(part.key), 'Starting'),
    restart: () => _ask('Restart', () => _repo.restartPart(part.key), 'Restarting'),
    stop: () => _ask(
      'Stop',
      () => _repo.stopPart(part.key),
      'Stopping',
      text: 'Only this part stops. Other parts may need it to work.',
    ),
  );

  /// [openTerminal] is null when there is no running container to open one in.
  Future<void> menu({VoidCallback? openTerminal}) => showActions(
    context,
    title: part.name,
    actions: [
      if (part.links.isNotEmpty)
        SheetAction('Open in the browser', LucideIcons.externalLink, () => openOneOf(context, part.links)),
      if (openTerminal != null) SheetAction('Open a terminal', LucideIcons.squareTerminal, openTerminal),
      SheetAction(
        'Redeploy',
        LucideIcons.rocket,
        () => _ask('Redeploy', () => _repo.startPart(part.key), 'Redeploying'),
        help: 'Applies changed settings to this part only.',
      ),
      SheetAction(
        'Pull latest image and redeploy',
        LucideIcons.refreshCw,
        () => _ask(
          'Redeploy',
          () => _repo.startPart(part.key, pull: true),
          'Redeploying',
          title: 'Pull and redeploy ${part.name}?',
        ),
      ),
      SheetAction(
        'Rebuild and redeploy',
        LucideIcons.hammer,
        () => _ask('Rebuild', () => _repo.startPart(part.key, rebuild: true), 'Rebuilding'),
        help: 'For a part that the compose file builds itself.',
      ),
    ],
  );
}
