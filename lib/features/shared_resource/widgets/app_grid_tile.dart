import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../ui/ui.dart';
import '../data/resource_item.dart';
import 'app_logo.dart';
import 'resource_tile.dart';

/// Apps as logos with their names, like on a phone's home screen. Hold one for its menu.
class AppIcons extends StatelessWidget {
  const AppIcons(this.apps, {super.key, required this.onChanged});
  final List<ResourceItem> apps;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final least = 78 * MediaQuery.textScalerOf(context).scale(12) / 12;
      final across = (box.maxWidth / least).floor().clamp(2, 8);
      final width = box.maxWidth / across;
      return Wrap(
        runSpacing: 4,
        children: [
          for (final a in apps)
            SizedBox(
              key: ValueKey(a.uuid),
              width: width,
              child: _AppIcon(a, onChanged: onChanged),
            ),
        ],
      );
    },
  );
}

class _AppIcon extends ConsumerWidget {
  const _AppIcon(this.app, {required this.onChanged});
  final ResourceItem app;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    return Semantics(
      container: true,
      button: true,
      value: app.status.label,
      child: InkWell(
        borderRadius: BorderRadius.circular(Gap.radiusCard),
        onTap: () => context.push(app.kind.route(app.uuid)),
        onLongPress: () {
          HapticFeedback.mediumImpact();
          showResourceMenu(context, ref, app, onChanged: onChanged);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  ResourceLogo(app, size: 52),
                  Positioned(
                    right: -3,
                    bottom: -3,
                    child: Container(
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(color: c.well, shape: BoxShape.circle),
                      child: StatusDot(app.status.tone, size: 9),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                app.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: context.t.caption.copyWith(color: c.fg, height: 1.25),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
