import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/session.dart';
import '../../core/router.dart';
import '../../core/theme/theme_controller.dart';
import '../../ui/ui.dart';

const _tabs = [
  (Routes.home, 'Home', LucideIcons.house),
  (Routes.apps, 'Apps', LucideIcons.layoutGrid),
  (Routes.servers, 'Servers', LucideIcons.server),
  (Routes.activity, 'Activity', LucideIcons.activity),
  (Routes.more, 'More', LucideIcons.ellipsis),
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
            height: taken,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.app.withValues(alpha: 0), c.app], stops: const [0, 0.9]),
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

/// The five main tabs on a phone, in a capsule of frosted glass. Only the open one says its name, which keeps it calm.
class FloatingBar extends ConsumerWidget {
  const FloatingBar({super.key, required this.selected, required this.onSelect});
  final int selected;
  final ValueChanged<int> onSelect;
  static const height = 58.0;
  static const _inset = 6.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(themeProvider.select((t) => t.tabNames));
    final c = context.c;
    final shape = BorderRadius.circular(height / 2);
    return Center(
      heightFactor: 1,
      child: Container(
        height: height,
        constraints: const BoxConstraints(maxWidth: 380),
        decoration: BoxDecoration(
          borderRadius: shape,
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: c.dark ? 0.4 : 0.08), blurRadius: 24, offset: const Offset(0, 8))],
        ),
        child: ClipRRect(
          borderRadius: shape,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(
              padding: const EdgeInsets.all(_inset),
              decoration: BoxDecoration(
                color: c.raised.withValues(alpha: 0.82),
                borderRadius: shape,
                border: Border.all(color: c.cardBorder),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: Row(children: [
                  for (final (i, t) in _tabs.indexed)
                    if (i == selected)
                      _BarItem(icon: t.$3, label: t.$2, selected: true, named: names, onTap: () => onSelect(i))
                    else
                      Expanded(
                        child: _BarItem(
                          icon: t.$3,
                          label: t.$2,
                          selected: false,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onSelect(i);
                          },
                        ),
                      ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({required this.icon, required this.label, required this.selected, this.named = true, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;

  /// Whether it says its name while it is open.
  final bool named;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final time = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260);
    final shape = BorderRadius.circular(FloatingBar.height / 2);
    final on = selected ? 1.0 : 0.0;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: label,
        child: InkWell(
          borderRadius: shape,
          onTap: onTap,
          child: TweenAnimationBuilder<double>(
            // Grows from nothing when its tab is opened.
            tween: Tween(begin: 0, end: on),
            duration: time,
            curve: Curves.easeOutCubic,
            builder: (context, open, _) => Container(
              height: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: 16 * open),
              decoration: BoxDecoration(color: c.accent.withValues(alpha: open), borderRadius: shape),
              child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 21, color: Color.lerp(c.fgDim, c.onAccent, open)),
                if (selected && named)
                  ClipRect(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      widthFactor: open,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8),
                        // Large text settings would push the other tabs out of the bar.
                        child: MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.2,
                          child: Text(label, maxLines: 1, softWrap: false, style: context.t.title.copyWith(fontSize: 13, height: 1.2, color: c.onAccent)),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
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
      decoration: BoxDecoration(color: selected ? c.selected : Colors.transparent, borderRadius: context.look.round(Gap.radiusControl)),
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
        child: InkWell(borderRadius: context.look.round(Gap.radiusControl), onTap: onTap, child: showLabel ? row : Tooltip(message: label, child: row)),
      ),
    );
  }
}
