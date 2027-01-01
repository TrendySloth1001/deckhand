import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_colors.dart';
import 'status.dart';

/// A note in the page, such as a warning about unsaved configuration.
class Callout extends StatelessWidget {
  const Callout(this.text, {super.key, this.title, this.tone = Tone.accent, this.action});
  final String? title;
  final String text;
  final Tone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final color = tone.of(context.c);
    final icon = switch (tone) {
      Tone.warning => LucideIcons.triangleAlert,
      Tone.error => LucideIcons.circleAlert,
      Tone.success => LucideIcons.circleCheck,
      _ => LucideIcons.info,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        border: Border.all(color: color.withValues(alpha: 0.22)),
        borderRadius: BorderRadius.circular(Gap.radiusCard),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 16, color: color)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(
              container: true,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (title != null) Text(title!, style: context.t.dim.copyWith(fontWeight: FontWeight.w600, color: color)),
                Text(text, style: context.t.dim),
              ]),
            ),
            if (action != null) Padding(padding: const EdgeInsets.only(top: 6), child: action!),
          ]),
        ),
      ]),
    );
  }
}

/// A permanent action, with what it does written next to it.
class DangerZone extends StatelessWidget {
  const DangerZone({super.key, required this.title, required this.text, required this.action});
  final String title;
  final String text;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.error.withValues(alpha: c.dark ? 0.08 : 0.04),
        border: Border.all(color: c.error.withValues(alpha: 0.25)),
        borderRadius: BorderRadius.circular(Gap.radiusCard),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: context.t.title),
        const SizedBox(height: 4),
        Text(text, style: context.t.dim),
        const SizedBox(height: 8),
        action,
      ]),
    );
  }
}
