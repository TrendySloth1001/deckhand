import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/session.dart';
import '../../core/router.dart';
import '../../ui/ui.dart';

const _tabs = [
  (Routes.home, 'Home', LucideIcons.house),
  (Routes.apps, 'Apps', LucideIcons.layoutGrid),
  (Routes.servers, 'Servers', LucideIcons.server),
  (Routes.activity, 'Activity', LucideIcons.rocket),
  (Routes.more, 'More', LucideIcons.settings),
];

int _tabFor(String location) {
  for (final (i, t) in _tabs.indexed) {
    if (i > 0 && (location == t.$1 || location.startsWith('${t.$1}/'))) return i;
  }
  if (location.startsWith('/deployments')) return 3;
  if (RegExp(r'^/(projects|import|applications|databases|services)(/|$)').hasMatch(location)) return 1;
  // Pages that the More tab lists, whatever they start with.
  if (RegExp(r'^/(audit|vulnerabilities|terminal)(/|$)').hasMatch(location)) return 4;
  return 0;
}

/// The frame around every signed-in screen: a bottom bar on a phone, a rail on anything wider.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  /// The connection whose data is on screen.
  late String? _shown = ref.read(sessionProvider).value?.active?.id;
  bool _clearing = false;

  /// What belongs to one Coolify must never be shown for another. A provider keeps its last value for
  /// as long as anything watches it, so the screens are taken away completely, the providers they
  /// used are thrown away, and only then the same addresses are opened for the new connection.
  Future<void> _clear() async {
    if (_clearing) return;
    _clearing = true;
    final app = ProviderScope.containerOf(context, listen: false);
    await WidgetsBinding.instance.endOfFrame;
    await app.pump();
    _clearing = false;
    if (mounted) setState(() => _shown = ref.read(sessionProvider).value?.active?.id);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final location = widget.location;
    final selected = _tabFor(location);
    final active = ref.watch(sessionProvider).value?.active;
    final same = active?.id == _shown;
    if (!same) _clear();
    final body = same && !_clearing ? widget.child : const SizedBox.expand();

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

    // Projects is the other half of the Apps tab.
    final atTab = location == Routes.projects || _tabs.any((t) => t.$1 == location);
    final media = MediaQuery.of(context);
    // The bar lies over the page, so the page is told to keep this much free at its end.
    final edge = math.max(12.0, media.padding.bottom * 0.75), taken = FloatingBar.height + edge;
    EdgeInsets room(EdgeInsets e) => atTab ? e.copyWith(bottom: taken) : e;
    return Material(
      color: c.app,
      child: Stack(children: [
        Positioned.fill(
          child: MediaQuery(
            data: media.copyWith(padding: room(media.padding), viewPadding: room(media.viewPadding)),
            child: body,
          ),
        ),
        if (atTab) ...[
          // Rows fade out behind the bar instead of showing under and beside it.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: taken + 16,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.app.withValues(alpha: 0), c.app], stops: const [0, 0.75]),
                ),
              ),
            ),
          ),
          Positioned(left: 12, right: 12, bottom: edge, child: FloatingBar(selected: selected, onSelect: (i) => context.go(_tabs[i].$1))),
        ],
      ]),
    );
  }
}

/// The five main tabs on a phone, in a rounded bar above the bottom edge.
class FloatingBar extends StatelessWidget {
  const FloatingBar({super.key, required this.selected, required this.onSelect});
  final int selected;
  final ValueChanged<int> onSelect;
  static const height = 64.0;
  static const _inset = 6.0, _radius = 22.0;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shape = BorderRadius.circular(_radius);
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: c.raised,
            borderRadius: shape,
            border: Border.all(color: c.controlBorder),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.16), blurRadius: 20, offset: const Offset(0, 6))],
          ),
          child: Material(
            type: MaterialType.transparency,
            borderRadius: shape,
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(_inset),
              child: Stack(children: [
                AnimatedAlign(
                  duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment(-1 + 2 * selected / (_tabs.length - 1), 0),
                  child: FractionallySizedBox(
                    widthFactor: 1 / _tabs.length,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: c.accentTint, borderRadius: BorderRadius.circular(_radius - _inset)),
                    ),
                  ),
                ),
                Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (i, t) in _tabs.indexed)
                    Expanded(
                      child: _BarItem(
                        icon: t.$3,
                        label: t.$2,
                        selected: i == selected,
                        onTap: () {
                          if (i != selected) HapticFeedback.selectionClick();
                          onSelect(i);
                        },
                      ),
                    ),
                ]),
              ]),
            ),
          ),
        ),
      ),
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
        borderRadius: BorderRadius.circular(FloatingBar._radius - FloatingBar._inset),
        onTap: onTap,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 20, color: selected ? c.accentText : c.fgDim),
          const SizedBox(height: 3),
          // Large text settings would push five labels out of the bar.
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.2,
            child: Text(label, maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: TextStyle(fontFamily: 'Geist', fontSize: 11, fontWeight: selected ? FontWeight.w600 : FontWeight.w500, color: selected ? c.fg : c.fgDim)),
          ),
        ]),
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
