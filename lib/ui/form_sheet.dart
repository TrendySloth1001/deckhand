import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api/api_client.dart';
import '../core/auth/app_lock.dart';
import 'async_view.dart';
import 'buttons.dart';
import 'callout.dart';
import 'fields.dart';
import 'sheets.dart';
import 'status.dart';

enum FieldKind { text, multiline, code, number, toggle, select, secret }

/// One setting. The same description draws its read-only row and its form field.
@immutable
class FieldSpec {
  const FieldSpec(
    this.key,
    this.label, {
    this.kind = FieldKind.text,
    this.help,
    this.hint,
    this.options = const [],
    this.required = false,
    this.editable = true,
    this.copyable = false,
    this.validate,
    this.visibleWhen,
    this.display,
    this.emptyText = 'Not set',
  });

  /// The name Coolify's API uses, so a 422 answer lands on the right field.
  final String key;
  final String label;
  final FieldKind kind;
  final String? help;
  final String? hint;
  final List<Option<Object>> options;
  final bool required;

  /// False for values that are shown but can't be changed here.
  final bool editable;
  final bool copyable;

  /// Returns a problem, or null if the value is fine.
  final String? Function(Object? value)? validate;
  final bool Function(Map<String, Object?> values)? visibleWhen;

  /// Overrides how the read-only row words the value.
  final String Function(Object? value)? display;
  final String emptyText;
}

/// Opens a form. Used behind an Edit or Create button, never as a screen of its own.
///
/// [onSave] gets only the values that changed when [changesOnly] is true. If it throws an
/// [ApiException] with field errors they appear under the fields, and the form stays open.
/// If a saved secret would be filled in, the phone's owner has to confirm before the form opens.
/// Returns true once saved.
Future<bool> showFormSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  required List<FieldSpec> fields,
  Map<String, Object?> initial = const {},
  required Future<void> Function(Map<String, Object?> values) onSave,
  String saveLabel = 'Save',
  bool changesOnly = true,
}) async {
  final holdsSecret = fields.any((f) => f.editable && f.kind == FieldKind.secret && '${initial[f.key] ?? ''}'.isNotEmpty);
  if (holdsSecret) {
    final lock = ProviderScope.containerOf(context, listen: false).read(appLockProvider.notifier);
    if (!await lock.confirm(title) || !context.mounted) return false;
  }
  return await showAppSheet<bool>(context, dismissible: false, builder: (_) => _FormSheet(title, subtitle, fields, initial, onSave, saveLabel, changesOnly)) ?? false;
}

class _FormSheet extends StatefulWidget {
  const _FormSheet(this.title, this.subtitle, this.fields, this.initial, this.onSave, this.saveLabel, this.changesOnly);
  final String title;
  final String? subtitle;
  final List<FieldSpec> fields;
  final Map<String, Object?> initial;
  final Future<void> Function(Map<String, Object?>) onSave;
  final String saveLabel;
  final bool changesOnly;
  @override
  State<_FormSheet> createState() => _FormSheetState();
}

class _FormSheetState extends State<_FormSheet> {
  late final List<FieldSpec> _fields = [for (final f in widget.fields) if (f.editable) f];
  late final Map<String, Object?> _values = {for (final f in _fields) f.key: _start(f)};
  late final Map<String, Object?> _first;
  final _text = <String, TextEditingController>{};
  Map<String, String> _errors = {};
  String? _problem;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // Before anything is typed, or the form would not know what changed.
    _first = Map.of(_values);
  }

  Object? _start(FieldSpec f) {
    final v = widget.initial[f.key];
    return switch (f.kind) {
      FieldKind.toggle => v == true,
      FieldKind.select => v,
      FieldKind.number => v?.toString() ?? '',
      _ => v?.toString() ?? '',
    };
  }

  TextEditingController _controller(FieldSpec f) => _text.putIfAbsent(f.key, () => TextEditingController(text: _values[f.key] as String));

  @override
  void dispose() {
    for (final t in _text.values) {
      t.dispose();
    }
    super.dispose();
  }

  bool get _dirty => _fields.any((f) => _values[f.key] != _first[f.key]);
  bool _shown(FieldSpec f) => f.visibleWhen?.call(_values) ?? true;

  /// Empty text becomes null and numbers become numbers, as the API expects.
  Object? _out(FieldSpec f) {
    final v = _values[f.key];
    if (v is! String) return v;
    if (f.kind == FieldKind.number) return num.tryParse(v.trim());
    if (f.kind == FieldKind.multiline || f.kind == FieldKind.code || f.kind == FieldKind.secret) return v.isEmpty ? null : v;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }

  Map<String, String> _check() {
    final e = <String, String>{};
    for (final f in _fields.where(_shown)) {
      final raw = _values[f.key], v = _out(f);
      if (f.kind == FieldKind.number && raw is String && raw.trim().isNotEmpty && v == null) {
        e[f.key] = 'Enter a number.';
      } else if (f.required && v == null) {
        e[f.key] = f.kind == FieldKind.select ? 'Choose one.' : '${f.label} is needed.';
      } else {
        final p = f.validate?.call(v);
        if (p != null) e[f.key] = p;
      }
    }
    return e;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final e = _check();
    setState(() {
      _errors = e;
      _problem = e.isEmpty ? null : 'Check the fields marked in red.';
    });
    if (e.isNotEmpty) return;
    final out = {
      for (final f in _fields)
        if (_shown(f) && (!widget.changesOnly || _values[f.key] != _first[f.key])) f.key: _out(f),
    };
    setState(() => _saving = true);
    try {
      await widget.onSave(out);
      if (mounted) Navigator.of(context).pop(true);
    } catch (err) {
      if (!mounted) return;
      final keys = {for (final f in _fields) f.key};
      final fromServer = err is ApiException ? err.fieldErrors : const <String, String>{};
      final other = [for (final x in fromServer.entries) if (!keys.contains(x.key)) x.value];
      setState(() {
        _saving = false;
        _errors = {for (final x in fromServer.entries) if (keys.contains(x.key)) x.key: x.value};
        _problem = [errorText(err), ...other].join(' ');
      });
    }
  }

  Future<void> _close() async {
    if (_saving) return;
    if (_dirty) {
      final ok = await confirmAction(context, title: 'Discard changes?', text: "What you changed hasn't been saved.", button: 'Discard', danger: true);
      if (ok == null) return;
    }
    if (mounted) Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (did, _) {
          if (!did) _close();
        },
        child: SheetBody(
          title: widget.title,
          subtitle: widget.subtitle,
          onClose: _close,
          buttons: [
            AppButton('Cancel', expand: true, onPressed: _saving ? null : _close),
            AppButton(widget.saveLabel, expand: true, kind: ButtonKind.primary, busy: _saving, onPressed: widget.changesOnly && !_dirty ? null : _save),
          ],
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_problem != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Callout(_problem!, tone: Tone.error)),
            for (final f in _fields)
              if (_shown(f)) Padding(key: ValueKey(f.key), padding: const EdgeInsets.only(bottom: 14), child: _field(f)),
          ]),
        ),
      );

  Widget _field(FieldSpec f) {
    void set(Object? v) => setState(() {
          _values[f.key] = v;
          _errors = Map.of(_errors)..remove(f.key);
        });
    final label = f.required ? '${f.label} *' : f.label;
    return switch (f.kind) {
      FieldKind.toggle => AppSwitchRow(label: f.label, help: f.help, value: _values[f.key] == true, onChanged: set),
      FieldKind.select => AppSelect<Object>(label: label, options: f.options, value: _values[f.key], help: f.help, error: _errors[f.key], onChanged: set),
      _ => AppTextField(
          label: label,
          controller: _controller(f),
          hint: f.hint,
          help: f.help,
          error: _errors[f.key],
          lines: switch (f.kind) { FieldKind.multiline => 3, FieldKind.code => 8, _ => 1 },
          code: f.kind == FieldKind.code,
          secret: f.kind == FieldKind.secret,
          keyboard: f.kind == FieldKind.number ? TextInputType.number : null,
          onChanged: set,
        ),
    };
  }
}
