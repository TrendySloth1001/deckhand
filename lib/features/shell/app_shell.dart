import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/session.dart';
import '../../core/router.dart';
import '../../ui/ui.dart';

const _tabs = [
  (Routes.home, 'Home', LucideIcons.layoutDashboard),
  (Routes.projects, 'Projects', LucideIcons.layers),
  (Routes.servers, 'Servers', LucideIcons.server),
  (Routes.activity, 'Activity', LucideIcons.rocket),
  (Routes.more, 'More', LucideIcons.settings),
];

int _tabFor(String location) {
  for (final (i, t) in _tabs.indexed) {
    if (i > 0 && (location == t.$1 || location.startsWith('${t.$1}/'))) return i;
  }
  if (location.startsWith('/deployments')) return 3;
  if (RegExp('^/(applications|databases|services)/').hasMatch(location)) return 1;
  if (location.startsWith('/terminal')) return 2;
  return 0;
}

/// The frame around every signed-in screen: a bottom bar on a phone, a rail on anything wider.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final selected = _tabFor(location);
    final active = ref.watch(sessionProvider).value?.active;
    // A new connection gets new screens, so nothing from the last one stays visible.
    final body = KeyedSubtree(key: ValueKey(active?.id), child: child);

    if (Breaks.isWide(context)) {
      final labels = MediaQuery.sizeOf(context).width >= 1100;
      return Material(
        color: c.app,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            width: labels ? 208 : 68,
            decoration: BoxDecoration(color: c.card, border: Border(right: BorderSide(color: c.cardBorder))),
            child: SafeArea(
              right: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (labels)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 14),
                      child: Text(active?.name ?? 'Deckhand', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t.title),
                    ),
                  for (final (i, t) in _tabs.indexed) _RailItem(icon: t.$3, label: t.$2, showLabel: labels, selected: i == selected, onTap: () => context.go(t.$1)),
                ]),
              ),
            ),
          ),
          Expanded(child: body),
        ]),
      );
    }

    final atTab = _tabs.any((t) => t.$1 == location);
    return Material(
      color: c.app,
      child: Column(children: [
        Expanded(child: atTab ? MediaQuery.removePadding(context: context, removeBottom: true, child: body) : body),
        if (atTab)
          Container(
            decoration: BoxDecoration(color: c.card, border: Border(top: BorderSide(color: c.cardBorder))),
            child: SafeArea(
              top: false,
              child: Row(children: [
                for (final (i, t) in _tabs.indexed) Expanded(child: _BarItem(icon: t.$3, label: t.$2, selected: i == selected, onTap: () => context.go(t.$1))),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({required this.icon, required this.label, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 20, color: selected ? c.accentText : c.fgFaint),
            const SizedBox(height: 3),
            // Large text settings would push five labels out of the bar.
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Text(label, maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: TextStyle(fontFamily: 'Geist', fontSize: 11, fontWeight: FontWeight.w500, color: selected ? c.fg : c.fgFaint)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({required this.icon, required this.label, required this.showLabel, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool showLabel;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final row = Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(color: selected ? c.selected : Colors.transparent, borderRadius: BorderRadius.circular(Gap.radiusControl)),
      child: Row(mainAxisAlignment: showLabel ? MainAxisAlignment.start : MainAxisAlignment.center, children: [
        Icon(icon, size: 18, color: selected ? c.accentText : c.fgFaint),
        if (showLabel) ...[const SizedBox(width: 10), Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t.dim.copyWith(fontWeight: FontWeight.w500, color: selected ? c.fg : c.fgDim)))],
      ]),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Semantics(
        button: true,
        selected: selected,
        label: showLabel ? null : label,
        child: InkWell(borderRadius: BorderRadius.circular(Gap.radiusControl), onTap: onTap, child: showLabel ? row : Tooltip(message: label, child: row)),
      ),
    );
  }
}
