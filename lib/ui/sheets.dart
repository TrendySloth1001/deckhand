import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_colors.dart';
import 'async_view.dart';
import 'buttons.dart';
import 'callout.dart';
import 'fields.dart';
import 'status.dart';

/// A short message at the bottom of the screen.
void toast(BuildContext context, String text, {Tone tone = Tone.neutral}) {
  final c = context.c;
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    behavior: SnackBarBehavior.floating,
    elevation: 0,
    backgroundColor: c.raised,
    margin: const EdgeInsets.all(12),
    duration: Duration(seconds: tone == Tone.error ? 6 : 3),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Gap.radiusCard), side: BorderSide(color: c.controlBorder)),
    content: Row(children: [
      if (tone != Tone.neutral) ...[StatusDot(tone, size: 7), const SizedBox(width: 10)],
      Expanded(child: Text(text, style: context.t.dim.copyWith(color: c.fg))),
    ]),
  ));
}

/// Runs something and says how it went. Returns true if it worked.
Future<bool> runAction(BuildContext context, Future<void> Function() action, {String? done}) async {
  try {
    await action();
    if (done != null && context.mounted) toast(context, done, tone: Tone.success);
    return true;
  } catch (e) {
    if (context.mounted) toast(context, errorText(e), tone: Tone.error);
    return false;
  }
}

/// A sheet from the bottom on a phone, and a centred panel on a tablet.
Future<T?> showAppSheet<T>(BuildContext context, {required WidgetBuilder builder, bool dismissible = true}) {
  // A list drops rows that scroll out of view, for example when the keyboard makes it shorter.
  // What opened this sheet has to stay until it is closed, or the sheet could no longer save.
  final keep = KeepAliveHandle();
  KeepAliveNotification(keep).dispatch(context);
  return _openSheet<T>(context, builder, dismissible).whenComplete(keep.dispose);
}

Future<T?> _openSheet<T>(BuildContext context, WidgetBuilder builder, bool dismissible) {
  final c = context.c;
  if (MediaQuery.sizeOf(context).width >= 720) {
    return showDialog<T>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: dismissible,
      builder: (ctx) => Dialog(
        backgroundColor: c.raised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Gap.radiusSheet), side: BorderSide(color: c.controlBorder)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 560, maxHeight: MediaQuery.sizeOf(ctx).height * 0.86), child: builder(ctx)),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    // Above the bottom bar too, so a tap on a tab can't throw away a half-filled form.
    useRootNavigator: true,
    isScrollControlled: true,
    isDismissible: dismissible,
    enableDrag: dismissible,
    useSafeArea: true,
    backgroundColor: c.raised,
    barrierColor: Colors.black54,
    elevation: 0,
    shape: RoundedRectangleBorder(borderRadius: const BorderRadius.vertical(top: Radius.circular(Gap.radiusSheet)), side: BorderSide(color: c.controlBorder)),
    clipBehavior: Clip.antiAlias,
    builder: (ctx) => Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom), child: builder(ctx)),
  );
}

/// The inside of a sheet: a title, scrolling content, and buttons that stay in view.
class SheetBody extends StatelessWidget {
  const SheetBody({super.key, required this.title, this.subtitle, required this.child, this.buttons = const [], this.onClose, this.padded = true});
  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget> buttons;
  final VoidCallback? onClose;
  final bool padded;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 6, 6),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Semantics(container: true, header: true, child: Text(title, style: context.t.title.copyWith(fontSize: 16))),
                  if (subtitle != null) Semantics(container: true, child: Text(subtitle!, style: context.t.caption)),
                ]),
              ),
              AppIconButton(Icons.close, label: 'Close', onPressed: onClose ?? () => Navigator.of(context).maybePop()),
            ]),
          ),
          Flexible(child: SingleChildScrollView(padding: padded ? const EdgeInsets.fromLTRB(16, 4, 16, 16) : const EdgeInsets.only(bottom: 12), child: child)),
          if (buttons.isNotEmpty)
            Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: context.c.cardBorder))),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: SafeArea(top: false, child: ButtonRow(buttons: buttons)),
            )
          else
            SizedBox(height: MediaQuery.paddingOf(context).bottom),
        ],
      );
}

class SheetAction {
  const SheetAction(this.label, this.icon, this.onTap, {this.danger = false, this.help});
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool danger;
  final String? help;
}

/// A menu of things to do with something.
Future<void> showActions(BuildContext context, {required String title, required List<SheetAction> actions}) => showAppSheet<void>(
      context,
      builder: (ctx) => SheetBody(
        title: title,
        padded: false,
        child: Material(
          type: MaterialType.transparency,
          child: Column(children: [
            for (final a in actions)
              InkWell(
                onTap: () {
                  Navigator.of(ctx).pop();
                  a.onTap();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  child: Row(children: [
                    Icon(a.icon, size: 18, color: a.danger ? ctx.c.error : ctx.c.fgDim),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(a.label, style: ctx.t.body.copyWith(color: a.danger ? ctx.c.error : null)),
                        if (a.help != null) Text(a.help!, style: ctx.t.caption),
                      ]),
                    ),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );

/// An extra choice inside a confirmation, such as "Also delete its volumes".
class ConfirmOption {
  const ConfirmOption(this.id, this.label, {this.initial = false, this.help});
  final String id;
  final String label;
  final bool initial;
  final String? help;
}

/// Asks before something risky. Returns the chosen option ids, or null if cancelled.
/// Give [typeToConfirm] for anything that can't be undone: that name must then be typed.
Future<Set<String>?> confirmAction(
  BuildContext context, {
  required String title,
  required String text,
  required String button,
  bool danger = false,
  String? typeToConfirm,
  List<ConfirmOption> options = const [],
}) =>
    showAppSheet<Set<String>>(context, builder: (_) => _Confirm(title, text, button, danger, typeToConfirm, options));

class _Confirm extends StatefulWidget {
  const _Confirm(this.title, this.text, this.button, this.danger, this.name, this.options);
  final String title, text, button;
  final bool danger;
  final String? name;
  final List<ConfirmOption> options;
  @override
  State<_Confirm> createState() => _ConfirmState();
}

class _ConfirmState extends State<_Confirm> {
  final _typed = TextEditingController();
  late final _chosen = {for (final o in widget.options) if (o.initial) o.id};

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = widget.name == null || _typed.text.trim() == widget.name!.trim();
    return SheetBody(
      title: widget.title,
      buttons: [
        AppButton('Cancel', expand: true, onPressed: () => Navigator.pop(context)),
        AppButton(widget.button, expand: true, kind: widget.danger ? ButtonKind.danger : ButtonKind.primary, onPressed: !ready ? null : () {
          HapticFeedback.mediumImpact();
          Navigator.pop(context, _chosen);
          return null;
        }),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.danger) Callout(widget.text, tone: Tone.error) else Text(widget.text, style: context.t.dim),
        for (final o in widget.options)
          AppSwitchRow(label: o.label, help: o.help, value: _chosen.contains(o.id), onChanged: (v) => setState(() => v ? _chosen.add(o.id) : _chosen.remove(o.id))),
        if (widget.name != null) ...[
          const SizedBox(height: 14),
          Text.rich(TextSpan(text: 'Type ', children: [TextSpan(text: widget.name, style: const TextStyle(fontWeight: FontWeight.w600)), const TextSpan(text: ' to confirm')]), style: context.t.dim),
          const SizedBox(height: 6),
          AppTextField(controller: _typed, label: null, hint: widget.name, onChanged: (_) => setState(() {})),
        ],
      ]),
    );
  }
}
