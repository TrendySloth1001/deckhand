import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_colors.dart';
import 'buttons.dart';
import 'full_view.dart';

/// Widths at which the layout changes.
abstract final class Breaks {
  static const rail = 720.0, twoColumns = 1000.0, maxContent = 1180.0;
  static bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= rail;
}

/// Every screen. Shows a title, an optional row of tabs, and a scrolling body with pull to refresh.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.title,
    this.titleWidget,
    this.leading,
    this.subtitle,
    this.actions = const [],
    this.tabs,
    this.children,
    this.body,
    this.onRefresh,
    this.bottomBar,
    this.narrow = false,
    this.notices = const [],
  }) : assert((children == null) != (body == null), 'Give either children or body');

  final String title;
  final Widget? titleWidget;

  /// A logo before the title. Very large letters need its room.
  final Widget? leading;

  /// One quiet line under the title, for example the project and environment.
  final Widget? subtitle;
  final List<Widget> actions;
  final AppTabs? tabs;

  /// Warnings above [children]. They can come and go without rebuilding the rest, which would break a form
  /// that is open at that moment. So don't put them in [children] with an `if`.
  final List<Widget> notices;

  /// Stacked with even spacing in a scrolling list.
  final List<Widget>? children;

  /// Fills the screen instead, for logs, a terminal or a long lazy list.
  final Widget? body;
  final Future<void> Function()? onRefresh;
  final Widget? bottomBar;

  /// Keeps text lines short on a tablet.
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final canPop = GoRouter.maybeOf(context)?.canPop() ?? Navigator.canPop(context);
    Widget content;
    if (body != null) {
      content = body!;
    } else {
      content = ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(12, 12, 12, 32 + MediaQuery.paddingOf(context).bottom),
        itemCount: math.max(children!.length, notices.isEmpty ? 0 : 1),
        separatorBuilder: (_, _) => SizedBox(height: context.look.space(12)),
        itemBuilder: (_, i) => i > 0
            ? children![i]
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final n in notices) Padding(padding: const EdgeInsets.only(bottom: 12), child: n),
                ]),
                if (children!.isNotEmpty) children!.first,
              ]),
      );
      if (onRefresh != null) content = RefreshIndicator(onRefresh: onRefresh!, color: c.accentText, backgroundColor: c.raised, child: content);
    }
    final width = narrow ? 720.0 : Breaks.maxContent;
    Widget page(bool full) => LayoutBuilder(builder: (context, box) {
      // On a wide screen the title, tabs and bottom buttons keep to the same column as the content.
      final side = math.max(0.0, (box.maxWidth - width) / 2);
      return Scaffold(
        backgroundColor: c.app,
        appBar: full ? null : AppBar(
          backgroundColor: c.app,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          automaticallyImplyLeading: false,
          leadingWidth: kToolbarHeight + side,
          leading: canPop ? Padding(padding: EdgeInsets.only(left: side), child: BackButton(color: c.fgDim)) : null,
          titleSpacing: canPop ? 0 : 16 + side,
          centerTitle: false,
          toolbarHeight: subtitle == null ? 52 : 62,
          title: _beside(context.largeText ? null : leading, Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(header: true, child: titleWidget ?? Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t.page.copyWith(fontSize: canPop ? 17 : 20))),
              if (subtitle != null) DefaultTextStyle.merge(style: context.t.caption, maxLines: 1, overflow: TextOverflow.ellipsis, child: subtitle!),
            ],
          )),
          actions: [...actions, SizedBox(width: 4 + side)],
          bottom: tabs?._inset(side) ?? PreferredSize(preferredSize: const Size.fromHeight(1), child: Container(height: 1, color: c.cardBorder)),
        ),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(constraints: BoxConstraints(maxWidth: body != null ? double.infinity : width), child: content),
        ),
        bottomNavigationBar: bottomBar == null || full ? null : SafeArea(child: Padding(padding: EdgeInsets.fromLTRB(12 + side, 6, 12 + side, 8), child: bottomBar)),
      );
    });
    if (body == null) return page(false);
    return ValueListenableBuilder(
      valueListenable: fullView,
      // The same widgets in both, so what the body shows stays as it is.
      builder: (context, full, _) => _Full(
        on: full,
        child: page(full),
      ),
    );
  }
}

Widget _beside(Widget? leading, Widget title) =>
    leading == null ? title : Row(children: [leading, const SizedBox(width: 10), Expanded(child: title)]);

/// Ends the full view with the phone's back button, and when the page closes.
class _Full extends StatefulWidget {
  const _Full({required this.on, required this.child});
  final bool on;
  final Widget child;
  @override
  State<_Full> createState() => _FullState();
}

class _FullState extends State<_Full> {
  @override
  void dispose() {
    if (widget.on) WidgetsBinding.instance.addPostFrameCallback((_) => setFullView(false));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !widget.on,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) setFullView(false);
        },
        child: widget.child,
      );
}

class AppTab {
  const AppTab(this.id, this.label, {this.icon, this.badge});
  final String id;
  final String label;
  final IconData? icon;
  final int? badge;
}

/// A scrolling row of sections, used in place of the website's settings sidebar.
class AppTabs extends StatefulWidget implements PreferredSizeWidget {
  const AppTabs({super.key, required this.tabs, required this.selected, required this.onSelect, this.side = 0});
  final List<AppTab> tabs;
  final String selected;
  final ValueChanged<String> onSelect;

  /// Empty space before the first tab, to line it up with the page.
  final double side;

  AppTabs _inset(double side) => AppTabs(key: key, tabs: tabs, selected: selected, onSelect: onSelect, side: side);

  @override
  Size get preferredSize => const Size.fromHeight(45);

  @override
  State<AppTabs> createState() => _AppTabsState();
}

class _AppTabsState extends State<AppTabs> {
  final _keys = <String, GlobalKey>{};

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _keys[widget.selected]?.currentContext;
        if (ctx != null && ctx.mounted) Scrollable.ensureVisible(ctx, alignment: 0.5, duration: const Duration(milliseconds: 200));
      });

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(AppTabs old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _reveal();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      height: 45,
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.cardBorder))),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: 8 + widget.side),
        child: Row(children: [
          for (final t in widget.tabs)
            Semantics(
              key: _keys.putIfAbsent(t.id, GlobalKey.new),
              button: true,
              selected: t.id == widget.selected,
              child: InkWell(
                onTap: () => widget.onSelect(t.id),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 2, color: t.id == widget.selected ? c.accentText : Colors.transparent))),
                  child: Row(children: [
                    if (t.icon != null) Padding(padding: const EdgeInsets.only(right: 6), child: Icon(t.icon, size: 14, color: t.id == widget.selected ? c.accentText : c.fgFaint)),
                    Text(t.label, style: context.t.dim.copyWith(fontWeight: FontWeight.w500, color: t.id == widget.selected ? c.fg : c.fgFaint)),
                    if (t.badge != null && t.badge! > 0) Padding(padding: const EdgeInsets.only(left: 5), child: Text('${t.badge}', style: context.t.caption)),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// Cards side by side when there is room: one column on a phone, more on a tablet.
class AppGrid extends StatelessWidget {
  const AppGrid({super.key, required this.children, this.minWidth = 300, this.gap = 12});
  final List<Widget> children;
  final double minWidth;
  final double gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final n = (box.maxWidth / minWidth).floor().clamp(1, 4);
        final w = (box.maxWidth - gap * (n - 1)) / n;
        return Wrap(spacing: gap, runSpacing: gap, children: [for (final w0 in children) SizedBox(width: w, child: w0)]);
      });
}

/// The main buttons for a resource, pinned under the page.
class ActionBar extends StatelessWidget {
  const ActionBar({super.key, required this.buttons});
  final List<AppButton> buttons;
  @override
  Widget build(BuildContext context) => ButtonRow(buttons: buttons);
}
