import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/restores.dart';
import 'confirm.dart';

/// Sends a backup from the phone to Coolify. Returns its upload id, or null if it was stopped.
Future<String?> showUpload(BuildContext context, String database, PlatformFile file) =>
    showAppSheet<String>(context, dismissible: false, builder: (_) => _Upload(database, file));

class _Upload extends ConsumerStatefulWidget {
  const _Upload(this.database, this.file);
  final String database;
  final PlatformFile file;
  @override
  ConsumerState<_Upload> createState() => _UploadState();
}

class _UploadState extends ConsumerState<_Upload> {
  CancelToken _cancel = CancelToken();
  double _done = 0;
  int? _size;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _send();
  }

  @override
  void dispose() {
    _cancel.cancel();
    super.dispose();
  }

  Future<void> _send() async {
    final cancel = _cancel = CancelToken();
    try {
      final size = await widget.file.length() ?? 0;
      if (!mounted) return;
      setState(() => _size = size);
      final id = await ref
          .read(restoreRepositoryProvider)
          .upload(
            widget.database,
            name: widget.file.name,
            size: size,
            bytes: widget.file.readAsByteStream(),
            cancel: cancel,
            onProgress: (d) {
              if (mounted) setState(() => _done = d);
            },
          );
      if (mounted) Navigator.of(context).pop(id);
    } catch (e) {
      if (mounted && !cancel.isCancelled) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) => SheetBody(
    title: 'Sending the backup',
    subtitle: 'Keep the app open until it is done.',
    onClose: () => Navigator.of(context).pop(),
    buttons: [
      AppButton('Cancel', expand: true, onPressed: () => Navigator.of(context).pop()),
      if (_error != null)
        AppButton(
          'Try again',
          expand: true,
          kind: ButtonKind.primary,
          onPressed: () {
            setState(() {
              _error = null;
              _done = 0;
            });
            return _send();
          },
        ),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) ...[Callout(problemText(_error!), tone: Tone.error), const SizedBox(height: Gap.m)],
        Text(widget.file.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t.body),
        const SizedBox(height: Gap.s),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            minHeight: 5,
            value: _done,
            color: context.c.accent,
            backgroundColor: context.c.selected,
          ),
        ),
        const SizedBox(height: Gap.xs),
        Text(_size == null ? 'Getting ready' : '${percent(_done * 100)} of ${bytes(_size)}', style: context.t.caption),
      ],
    ),
  );
}
