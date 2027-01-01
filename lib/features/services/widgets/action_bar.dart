import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/ui.dart';
import '../data/repository.dart';
import '../data/service.dart';

/// At most two buttons, so that their words fit on a narrow phone, and the rest behind a menu.
class _Bar extends StatelessWidget {
  const _Bar({required this.title, required this.buttons, required this.more});
  final String title;
  final List<AppButton> buttons;
  final List<SheetAction> more;

  @override
  Widget build(BuildContext context) {
    // With very large text the words need the room that the icons take, and a little less size, to stay whole.
    final large = MediaQuery.textScalerOf(context).scale(10) > 15;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.6,
      child: Row(
        children: [
          Expanded(
            child: ActionBar(
              buttons: [
                for (final b in buttons)
                  AppButton(b.label, icon: large ? null : b.icon, kind: b.kind, expand: true, onPressed: b.onPressed),
              ],
            ),
          ),
          AppIconButton(
            LucideIcons.ellipsisVertical,
            label: 'More actions',
            onPressed: () => showActions(context, title: title, actions: more),
          ),
        ],
      ),
    );
  }
}

/// Start, stop and restart for the whole service.
class ServiceActionBar extends ConsumerWidget {
  const ServiceActionBar(this.service, {super.key});
  final Service service;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(servicesProvider);
    final up = service.status.running || service.status.changing;
    Future<void> run(Future<void> Function() action, String done) async {
      await runAction(context, action, done: done);
      if (context.mounted) reloadService(ref, service.uuid);
    }

    Future<void> restart({bool pull = false}) async {
      final ok = await confirmAction(
        context,
        title: pull ? 'Pull latest images and restart?' : 'Restart this service?',
        text: pull
            ? 'Coolify downloads the newest images, then stops and starts every part. The service is not available meanwhile.'
            : 'Every part stops and starts again. The service is not available meanwhile.',
        button: 'Restart',
      );
      if (ok != null) await run(() => repo.restart(service.uuid, pull: pull), 'Restarting');
    }

    Future<void> stop() async {
      final ok = await confirmAction(
        context,
        title: 'Stop this service?',
        text:
            'Every part of ${service.name} stops and its containers are removed. Data that is not in a volume is lost.',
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
      if (ok != null) {
        await run(() => repo.stop(service.uuid, cleanUp: ok.contains('cleanup')), 'Stopping');
      }
    }

    Future<void> start() => run(() => repo.start(service.uuid), 'Starting');

    return _Bar(
      title: service.name,
      buttons: up
          ? [
              AppButton('Restart', icon: LucideIcons.rotateCw, onPressed: restart),
              AppButton('Stop', icon: LucideIcons.circleStop, onPressed: stop),
            ]
          : [AppButton('Start', icon: LucideIcons.play, kind: ButtonKind.primary, onPressed: start)],
      more: [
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
}

/// The same for one part.
class PartActionBar extends ConsumerWidget {
  const PartActionBar(this.part, {super.key});
  final ServicePart part;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(servicesProvider);
    final up = part.status.running || part.status.changing;
    Future<void> run(Future<void> Function() action, String done) async {
      await runAction(context, action, done: done);
      if (context.mounted) reloadService(ref, part.key.service);
    }

    Future<void> ask(String title, String text, String button, Future<void> Function() action, String done) async {
      final ok = await confirmAction(context, title: title, text: text, button: button, danger: button == 'Stop');
      if (ok != null) await run(action, done);
    }

    const gap = 'It is not available meanwhile. The other parts keep running.';
    return _Bar(
      title: part.name,
      buttons: up
          ? [
              AppButton(
                'Restart',
                icon: LucideIcons.rotateCw,
                onPressed: () =>
                    ask('Restart ${part.name}?', gap, 'Restart', () => repo.restartPart(part.key), 'Restarting'),
              ),
              AppButton(
                'Stop',
                icon: LucideIcons.circleStop,
                onPressed: () => ask(
                  'Stop ${part.name}?',
                  'Only this part stops. Other parts may need it to work.',
                  'Stop',
                  () => repo.stopPart(part.key),
                  'Stopping',
                ),
              ),
            ]
          : [
              AppButton(
                'Start',
                icon: LucideIcons.play,
                kind: ButtonKind.primary,
                onPressed: () => run(() => repo.startPart(part.key), 'Starting'),
              ),
            ],
      more: [
        SheetAction(
          'Redeploy',
          LucideIcons.play,
          () => ask('Redeploy ${part.name}?', gap, 'Redeploy', () => repo.startPart(part.key), 'Redeploying'),
          help: 'Applies changed settings to this part only.',
        ),
        SheetAction(
          'Pull latest image and redeploy',
          LucideIcons.refreshCw,
          () => ask(
            'Pull and redeploy ${part.name}?',
            gap,
            'Redeploy',
            () => repo.startPart(part.key, pull: true),
            'Redeploying',
          ),
        ),
        SheetAction(
          'Rebuild and redeploy',
          LucideIcons.hammer,
          () =>
              ask('Rebuild ${part.name}?', gap, 'Rebuild', () => repo.startPart(part.key, rebuild: true), 'Rebuilding'),
          help: 'For a part that the compose file builds itself.',
        ),
      ],
    );
  }
}
