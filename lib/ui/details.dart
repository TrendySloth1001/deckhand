import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/auth/app_lock.dart';
import '../core/theme/app_colors.dart';
import 'buttons.dart';
import 'code_view.dart';
import 'form_sheet.dart';
import 'list.dart';
import 'section.dart';
import 'sheets.dart';
import 'status.dart';

/// Settings shown as plain rows with an Edit button, which opens them as a form.
/// This is how every setting in the app is shown.
class EditableSection extends StatelessWidget {
  const EditableSection({
    super.key,
    required this.title,
    this.subtitle,
    required this.fields,
    required this.values,
    this.onSave,
    this.savedText = 'Saved',
    this.extraActions = const [],
    this.footer,
  });

  final String title;
  final String? subtitle;
  final List<FieldSpec> fields;
  final Map<String, Object?> values;

  /// Gets only what changed. Leave it out for a section that can't be edited.
  final Future<void> Function(Map<String, Object?> changes)? onSave;

  /// For example "Saved. Redeploy to use the new settings."
  final String savedText;
  final List<Widget> extraActions;
  final Widget? footer;

  Future<void> _edit(BuildContext context) async {
    final ok = await showFormSheet(context, title: 'Edit ${inSentence(title)}', fields: fields, initial: values, onSave: onSave!);
    if (ok && context.mounted) toast(context, savedText, tone: Tone.success);
  }

  @override
  Widget build(BuildContext context) => AppSection(
        title: title,
        subtitle: subtitle,
        padded: false,
        actions: [
          ...extraActions,
          if (onSave != null && fields.any((f) => f.editable)) AppButton('Edit', icon: LucideIcons.pencil, onPressed: () {
            _edit(context);
            return null;
          }),
        ],
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppRows(children: [
            for (final f in fields)
              if (f.visibleWhen?.call(values) ?? true) DetailRow.forField(f, values[f.key]),
          ]),
          ?footer,
        ]),
      );
}

/// Lowercases a heading for use inside a sentence, but leaves names such as CPU and GitHub alone.
String inSentence(String heading) => heading
    .split(' ')
    .map((w) => w.length > 1 && w.substring(1) != w.substring(1).toLowerCase() ? w : w.toLowerCase())
    .join(' ');

/// A name and its value.
class DetailRow extends ConsumerStatefulWidget {
  const DetailRow(this.label, this.value, {super.key, this.help, this.copyable = false, this.secret = false, this.code = false, this.child, this.emptyText = 'Not set'});

  factory DetailRow.forField(FieldSpec f, Object? v) {
    final text = f.display != null
        ? f.display!(v)
        : switch (f.kind) {
            FieldKind.toggle => v == null ? null : (v == true ? 'On' : 'Off'),
            FieldKind.select => f.options.where((o) => o.value == v).firstOrNull?.label ?? v?.toString(),
            _ => v?.toString(),
          };
    return DetailRow(
      f.label,
      text,
      help: f.help,
      copyable: f.copyable,
      secret: f.kind == FieldKind.secret,
      code: f.kind == FieldKind.code,
      emptyText: f.emptyText,
      child: f.kind == FieldKind.toggle && f.display == null && v != null ? StatusBadge.text(v == true ? 'On' : 'Off', v == true ? Tone.success : Tone.neutral) : null,
    );
  }

  final String label;
  final String? value;
  final String? help;
  final bool copyable;

  /// Hidden until the phone's owner asks to see it.
  final bool secret;
  final bool code;
  final Widget? child;
  final String emptyText;

  @override
  ConsumerState<DetailRow> createState() => _DetailRowState();
}

class _DetailRowState extends ConsumerState<DetailRow> {
  bool _shown = false;
  final _help = GlobalKey<TooltipState>();

  @override
  void didUpdateWidget(DetailRow old) {
    super.didUpdateWidget(old);
    // Rows above it came or went, so this is another field now, and nobody asked to see that one.
    if (old.label != widget.label) _shown = false;
  }

  Future<bool> _allowed() => ref.read(appLockProvider.notifier).confirm('Show ${widget.label.toLowerCase()}');

  @override
  Widget build(BuildContext context) {
    final c = context.c, t = context.t;
    final has = widget.value != null && widget.value!.isNotEmpty;
    final hidden = widget.secret && has && !_shown;
    final Widget value;
    if (widget.child != null) {
      value = widget.child!;
    } else if (!has) {
      value = Text(widget.emptyText, style: t.body.copyWith(color: c.fgFaint));
    } else if (hidden) {
      value = Text('••••••••', semanticsLabel: 'Hidden', style: t.code);
    } else if (widget.code) {
      value = Padding(padding: const EdgeInsets.only(top: 4), child: CodeView(widget.value!, maxHeight: 180, secret: widget.secret));
    } else {
      value = Text(widget.value!, style: widget.secret || widget.copyable ? t.code.copyWith(fontSize: 13) : t.body);
    }
    // Read out as one item, with the help as a button of its own.
    Widget words = Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 0, 9),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: Text(widget.label, style: t.caption)),
            if (widget.help != null)
              Semantics(
                container: true,
                button: true,
                label: 'About ${widget.label}',
                tooltip: widget.help,
                onTap: () => _help.currentState?.ensureTooltipVisible(),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4), child: Icon(LucideIcons.info, size: 12, color: c.fgFaint)),
              ),
          ]),
          const SizedBox(height: 1),
          value,
        ]),
      ),
    );
    if (widget.help != null) {
      // The icon is too small to hit, so a tap anywhere on the words shows the help.
      words = Tooltip(
        key: _help,
        message: widget.help!,
        triggerMode: TooltipTriggerMode.tap,
        showDuration: const Duration(seconds: 6),
        margin: const EdgeInsets.symmetric(horizontal: 24),
        excludeFromSemantics: true,
        child: SizedBox(width: double.infinity, child: words),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Row(children: [
        Expanded(child: words),
        if (widget.secret && has)
          AppIconButton(_shown ? LucideIcons.eyeOff : LucideIcons.eye, size: 16, label: _shown ? 'Hide ${widget.label}' : 'Show ${widget.label}', onPressed: () async {
            if (_shown || await _allowed()) {
              if (mounted) setState(() => _shown = !_shown);
            }
          }),
        if ((widget.copyable || widget.secret) && has && !widget.code)
          AppIconButton(LucideIcons.copy, size: 15, label: 'Copy ${widget.label}', onPressed: () async {
            if (widget.secret && !_shown && !await _allowed()) return;
            if (context.mounted) await copyText(context, widget.value!, what: '${widget.label} copied', secret: widget.secret);
          }),
        const SizedBox(width: 4),
      ]),
    );
  }
}
