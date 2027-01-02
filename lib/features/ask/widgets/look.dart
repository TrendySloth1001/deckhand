import 'package:flutter/material.dart';

import '../../../ui/ui.dart';
import '../data/actions.dart';
import '../data/settings.dart';

/// What each check looks like in a list.
IconData checkIcon(String name) => switch (name) {
  'list_resources' => LucideIcons.boxes,
  'resource_details' => LucideIcons.clipboardList,
  'recent_deployments' => LucideIcons.rocket,
  'deployment_log' => LucideIcons.hammer,
  'runtime_log' => LucideIcons.scrollText,
  'variable_names' => LucideIcons.braces,
  'container_states' => LucideIcons.container,
  'server_usage' => LucideIcons.activity,
  'server_specs' => LucideIcons.cpu,
  _ => LucideIcons.octagonX,
};

IconData powerIcon(AskPower p) => switch (p) {
  AskPower.apps => LucideIcons.power,
  AskPower.settings => LucideIcons.slidersHorizontal,
  AskPower.look => LucideIcons.squareTerminal,
  AskPower.lookAlone => LucideIcons.zap,
  AskPower.repair => LucideIcons.wrench,
};

IconData planIcon(Plan p) => switch (p.verb) {
  'Deploy' => LucideIcons.rocket,
  'Restart' => LucideIcons.rotateCw,
  'Start' => LucideIcons.play,
  'Stop' => LucideIcons.square,
  _ => powerIcon(p.power),
};

/// Goes by what a question is about.
IconData questionIcon(String q) {
  bool has(String words) => RegExp(words, caseSensitive: false).hasMatch(q);
  if (has('memory|slow')) return LucideIcons.gauge;
  if (has('disk')) return LucideIcons.layers;
  if (has('changed|longest')) return LucideIcons.history;
  if (has('restart')) return LucideIcons.rotateCw;
  if (has('log')) return LucideIcons.scrollText;
  if (has('fail|deployment')) return LucideIcons.rocket;
  return LucideIcons.heartPulse;
}

/// An icon on a soft ground of its own colour.
class TintIcon extends StatelessWidget {
  const TintIcon(this.icon, {super.key, this.color, this.size = 32});
  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.c.accentText;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: context.look.round(size / 4)),
      child: Icon(icon, size: size / 2, color: c),
    );
  }
}
