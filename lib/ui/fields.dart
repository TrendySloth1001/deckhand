import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_colors.dart';
import 'buttons.dart';
import 'sheets.dart';

class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.initial,
    this.hint,
    this.help,
    this.error,
    this.onChanged,
    this.onSubmitted,
    this.lines = 1,
    this.code = false,
    this.secret = false,
    this.enabled = true,
    this.keyboard,
    this.autofocus = false,
    this.leading,
    this.suffix,
    this.action,
  });

  final String? label;
  final TextEditingController? controller;
  final String? initial;
  final String? hint;
  final String? help;
  final String? error;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int lines;
  final bool code;
  final bool secret;
  final bool enabled;
  final TextInputType? keyboard;
  final bool autofocus;
  final IconData? leading;
  final Widget? suffix;
  final TextInputAction? action;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  TextEditingController? _own;
  bool _hidden = true;
  TextEditingController get _c => widget.controller ?? (_own ??= TextEditingController(text: widget.initial));

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    OutlineInputBorder border(Color color, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(Gap.radiusControl), borderSide: BorderSide(color: color, width: w));
    final plain = widget.code || widget.secret || widget.keyboard == TextInputType.url;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (widget.label != null) Padding(padding: const EdgeInsets.only(bottom: 5), child: ExcludeSemantics(child: Text(widget.label!, style: context.t.dim.copyWith(fontWeight: FontWeight.w500)))),
      Semantics(
        container: true,
        label: widget.label,
        child: TextField(
          controller: _c,
          enabled: widget.enabled,
          autofocus: widget.autofocus,
          obscureText: widget.secret && _hidden,
          autocorrect: !plain,
          enableSuggestions: !plain,
          textCapitalization: TextCapitalization.none,
          smartDashesType: SmartDashesType.disabled,
          smartQuotesType: SmartQuotesType.disabled,
          keyboardType: widget.keyboard ?? (widget.lines > 1 ? TextInputType.multiline : null),
          textInputAction: widget.action,
          minLines: widget.secret ? 1 : widget.lines,
          maxLines: widget.secret ? 1 : (widget.lines > 1 ? widget.lines + 8 : 1),
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          style: widget.code ? context.t.code.copyWith(fontSize: 13) : context.t.body.copyWith(fontSize: 15),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: c.control,
            hintText: widget.hint,
            hintStyle: TextStyle(color: c.fgFaint),
            errorText: widget.error,
            errorMaxLines: 4,
            errorStyle: TextStyle(color: c.error, fontSize: 12),
            helperText: widget.help,
            helperMaxLines: 5,
            helperStyle: context.t.caption,
            contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 12),
            prefixIcon: widget.leading == null ? null : Icon(widget.leading, size: 16, color: c.fgFaint),
            prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            suffixIcon: widget.secret
                ? IconButton(tooltip: _hidden ? 'Show' : 'Hide', icon: Icon(_hidden ? LucideIcons.eye : LucideIcons.eyeOff, size: 16, color: c.fgFaint), onPressed: () => setState(() => _hidden = !_hidden))
                : widget.suffix,
            border: border(c.controlBorder),
            enabledBorder: border(c.controlBorder),
            disabledBorder: border(c.cardBorder),
            focusedBorder: border(c.accentText, 1.4),
            errorBorder: border(c.error),
            focusedErrorBorder: border(c.error, 1.4),
          ),
        ),
      ),
    ]);
  }
}

class AppSwitchRow extends StatelessWidget {
  const AppSwitchRow({super.key, required this.label, this.help, required this.value, required this.onChanged});
  final String label;
  final String? help;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(children: [
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: context.t.body),
                if (help != null) Text(help!, style: context.t.caption),
              ]),
            ),
            const SizedBox(width: 12),
            Switch.adaptive(
              value: value,
              onChanged: onChanged,
              // A shape needs less contrast than letters do.
              activeThumbColor: contrast(Colors.white, c.accent) >= 3 ? Colors.white : c.onAccent,
              activeTrackColor: c.accent,
              inactiveTrackColor: c.dark ? const Color(0xFF3A3A3A) : const Color(0xFFD4D4D4),
              inactiveThumbColor: Colors.white,
              trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
            ),
          ]),
        ),
      ),
    );
  }
}

class Option<T> {
  const Option(this.value, this.label, {this.help, this.icon});
  final T value;
  final String label;
  final String? help;
  final IconData? icon;
}

/// Opens a list to pick from. Returns null if nothing was picked.
Future<Option<T>?> pickOption<T>(BuildContext context, {required String title, required List<Option<T>> options, T? selected}) => showAppSheet<Option<T>>(
      context,
      builder: (_) => _Picker<T>(title, options, selected),
    );

class _Picker<T> extends StatefulWidget {
  const _Picker(this.title, this.options, this.selected);
  final String title;
  final List<Option<T>> options;
  final T? selected;
  @override
  State<_Picker<T>> createState() => _PickerState<T>();
}

class _PickerState<T> extends State<_Picker<T>> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final list = [for (final o in widget.options) if (o.label.toLowerCase().contains(_q.toLowerCase())) o];
    return SheetBody(
      title: widget.title,
      padded: false,
      child: Material(
        type: MaterialType.transparency,
        child: Column(children: [
          if (widget.options.length > 9)
            Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: AppTextField(label: null, hint: 'Search', leading: LucideIcons.search, onChanged: (v) => setState(() => _q = v))),
          if (list.isEmpty) Padding(padding: const EdgeInsets.all(20), child: Text('Nothing matches.', style: context.t.dim)),
          for (final o in list)
            Semantics(
              selected: o.value == widget.selected,
              button: true,
              child: InkWell(
                onTap: () => Navigator.pop(context, o),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(children: [
                    if (o.icon != null) Padding(padding: const EdgeInsets.only(right: 12), child: Icon(o.icon, size: 17, color: context.c.fgDim)),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(o.label, style: context.t.body),
                        if (o.help != null) Text(o.help!, style: context.t.caption),
                      ]),
                    ),
                    if (o.value == widget.selected) Icon(LucideIcons.check, size: 16, color: context.c.accentText),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

class AppSelect<T> extends StatelessWidget {
  const AppSelect({super.key, required this.label, required this.options, required this.value, required this.onChanged, this.help, this.error, this.hint = 'Choose'});
  final String? label;
  final List<Option<T>> options;
  final T? value;
  final ValueChanged<T>? onChanged;
  final String? help;
  final String? error;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final now = options.where((o) => o.value == value).firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (label != null) Padding(padding: const EdgeInsets.only(bottom: 5), child: ExcludeSemantics(child: Text(label!, style: context.t.dim.copyWith(fontWeight: FontWeight.w500)))),
      Semantics(
        button: true,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(Gap.radiusControl),
          onTap: onChanged == null
              ? null
              : () async {
                  final o = await pickOption<T>(context, title: label ?? 'Choose', options: options, selected: value);
                  if (o != null) onChanged!(o.value);
                },
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(color: c.control, border: Border.all(color: error == null ? c.controlBorder : c.error), borderRadius: BorderRadius.circular(Gap.radiusControl)),
            child: Row(children: [
              Expanded(child: Text(now?.label ?? hint, maxLines: context.largeText ? null : 1, overflow: context.largeText ? null : TextOverflow.ellipsis, style: context.t.body.copyWith(fontSize: 15, color: now == null ? c.fgFaint : null))),
              Icon(LucideIcons.chevronsUpDown, size: 14, color: c.fgFaint),
            ]),
          ),
        ),
      ),
      if (error != null || help != null)
        Padding(padding: const EdgeInsets.only(top: 4, left: 2), child: Text(error ?? help!, style: context.t.caption.copyWith(color: error == null ? null : c.error))),
    ]);
  }
}

/// Two to four choices side by side, or under each other when large letters don't fit.
class AppSegmented<T> extends StatelessWidget {
  const AppSegmented({super.key, required this.options, required this.value, required this.onChanged});
  final List<Option<T>> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: c.control, border: Border.all(color: c.controlBorder), borderRadius: BorderRadius.circular(8)),
      child: LayoutBuilder(builder: (context, box) {
        final stacked = context.largeText && !labelsFit(context, options.map((o) => o.label), _Segment.style(context), box.maxWidth / options.length - 2);
        final segments = [for (final o in options) _Segment(o.label, selected: o.value == value, onTap: () => onChanged(o.value))];
        return stacked
            ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: segments)
            : Row(children: [for (final s in segments) Expanded(child: s)]);
      }),
    );
  }
}

class _Segment extends StatefulWidget {
  const _Segment(this.label, {required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  static TextStyle style(BuildContext context) => context.t.dim.copyWith(fontWeight: FontWeight.w500);

  @override
  State<_Segment> createState() => _SegmentState();
}

class _SegmentState extends State<_Segment> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final c = context.c, on = widget.selected;
    return Semantics(
      container: true,
      button: true,
      selected: on,
      child: PressTarget(
        onPressed: widget.onTap,
        onFocus: (v) => setState(() => _focused = v),
        child: Container(
          constraints: const BoxConstraints(minHeight: 38),
          alignment: Alignment.center,
          foregroundDecoration: _focused ? focusRing(c, radius: 5) : null,
          decoration: BoxDecoration(
            color: on ? (c.dark ? c.accentTint : c.selected) : Colors.transparent,
            border: Border.all(color: on ? (c.dark ? c.accentBorder : c.cardBorder) : Colors.transparent),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(widget.label, maxLines: context.largeText ? null : 1, overflow: context.largeText ? null : TextOverflow.ellipsis, textAlign: TextAlign.center, style: _Segment.style(context).copyWith(color: on ? c.fg : c.fgFaint)),
        ),
      ),
    );
  }
}

/// A search box for filtering a list on the same screen.
class SearchField extends StatelessWidget {
  const SearchField({super.key, required this.onChanged, this.hint = 'Search', this.autofocus = false});
  final ValueChanged<String> onChanged;
  final String hint;
  final bool autofocus;
  @override
  Widget build(BuildContext context) => AppTextField(label: null, hint: hint, leading: LucideIcons.search, onChanged: onChanged, autofocus: autofocus, action: TextInputAction.search);
}
