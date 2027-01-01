import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/app_lock.dart';
import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/dotenv.dart';
import '../data/envs.dart';

/// Edits all variables as .env text, and says what will change before it is saved.
Future<void> editEnvsAsText(
  BuildContext context,
  WidgetRef ref,
  EnvScope scope,
  List<EnvVar> envs, {
  bool preview = false,
}) async {
  final lock = ref.read(appLockProvider.notifier);
  if (!await lock.confirm('Show all variables') || !context.mounted) return;
  final saved = await showAppSheet<bool>(
    context,
    dismissible: false,
    builder: (_) => _BulkSheet(scope, envs, preview, ref.read(envRepositoryProvider), lock),
  );
  if (!context.mounted) return;
  // Null or false can still follow a save that stopped halfway.
  ref.invalidate(envsProvider(scope));
  if (saved == true) toast(context, 'Saved. Redeploy to use them.', tone: Tone.success);
}

class _BulkSheet extends StatefulWidget {
  const _BulkSheet(this.scope, this.envs, this.preview, this.repository, this.lock);
  final EnvScope scope;
  final List<EnvVar> envs;
  final bool preview;
  final EnvRepository repository;
  final AppLock lock;
  @override
  State<_BulkSheet> createState() => _BulkSheetState();
}

class _BulkSheetState extends State<_BulkSheet> {
  late final _first = toDotenv(widget.envs);
  late final _text = TextEditingController(text: _first);
  EnvChanges? _review;
  String? _problem;
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _check() => setState(() {
    try {
      final changes = EnvChanges.between(widget.envs, parseDotenv(_text.text));
      _problem = changes.isEmpty ? 'Nothing has changed.' : null;
      _review = changes.isEmpty ? null : changes;
    } on FormatException catch (e) {
      _problem = e.message;
    }
  });

  Future<void> _save() async {
    final r = _review!;
    if (r.remove.isNotEmpty) {
      final ok = await widget.lock.confirm('Delete ${count(r.remove.length, 'variable')}');
      if (!ok || !mounted) return;
    }
    setState(() {
      _saving = true;
      _problem = null;
    });
    try {
      final data = [
        for (final e in {...r.add, ...r.change}.entries)
          {
            'key': e.key,
            'value': e.value,
            if (e.value.contains('\n')) 'is_multiline': true,
            if (widget.scope.application) 'is_preview': widget.preview,
          },
      ];
      if (data.isNotEmpty) await widget.repository.bulk(widget.scope, data);
      for (final e in r.remove) {
        await widget.repository.delete(widget.scope, e);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _problem = '${errorText(e)} Some changes may be saved already. Close this and check the list.';
      });
    }
  }

  Future<void> _close() async {
    if (_saving) return;
    if (_text.text != _first) {
      final ok = await confirmAction(
        context,
        title: 'Discard changes?',
        text: "What you changed hasn't been saved.",
        button: 'Discard',
        danger: true,
      );
      if (ok == null) return;
    }
    if (mounted) Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    final review = _review;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) _close();
      },
      child: SheetBody(
        title: review == null ? 'Edit as text' : 'Check the changes',
        subtitle: widget.scope.application ? (widget.preview ? 'Preview variables' : 'Production variables') : null,
        onClose: _close,
        buttons: review == null
            ? [
                AppButton('Cancel', expand: true, onPressed: _close),
                AppButton('Review', expand: true, kind: ButtonKind.primary, onPressed: _check),
              ]
            : [
                AppButton('Back', expand: true, onPressed: _saving ? null : () => setState(() => _review = null)),
                AppButton('Save', expand: true, kind: ButtonKind.primary, busy: _saving, onPressed: _save),
              ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Gap.m,
          children: [
            if (_problem != null) Callout(_problem!, tone: Tone.error),
            if (review == null)
              AppTextField(
                label: null,
                controller: _text,
                lines: 12,
                code: true,
                hint: 'NAME=value',
                help:
                    'One per line. A line you take out deletes that variable. Put a value with # or spaces in quotes.',
              )
            else ...[
              _group(context, 'Add', review.add.keys, Tone.success),
              _group(context, 'Change', review.change.keys, Tone.warning),
              _group(context, 'Delete', review.remove.map((e) => e.key), Tone.error),
            ],
          ],
        ),
      ),
    );
  }

  Widget _group(BuildContext context, String title, Iterable<String> keys, Tone tone) => keys.isEmpty
      ? const SizedBox.shrink()
      : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusBadge.text('$title ${count(keys.length, 'variable')}', tone),
            const SizedBox(height: Gap.xs),
            for (final k in keys) Text(k, style: context.t.code),
          ],
        );
}
