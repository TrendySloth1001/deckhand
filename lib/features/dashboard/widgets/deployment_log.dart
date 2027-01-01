import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../ui/ui.dart';
import '../data/deployments.dart';

/// The deployment's log with search, hidden lines, copy and share.
class DeploymentLog extends StatefulWidget {
  const DeploymentLog(this.detail, {super.key});
  final DeploymentDetail detail;

  @override
  State<DeploymentLog> createState() => _DeploymentLogState();
}

class _DeploymentLogState extends State<DeploymentLog> {
  final _shareKey = GlobalKey();
  String _query = '';
  bool _hidden = false;
  late List<LogLine> _lines = _build();

  @override
  void didUpdateWidget(DeploymentLog old) {
    super.didUpdateWidget(old);
    if (!identical(old.detail, widget.detail)) _lines = _build();
  }

  List<LogLine> _build() {
    final time = DateFormat('HH:mm:ss');
    return [
      for (final e in widget.detail.logs ?? const <DeployLogEntry>[])
        if (_hidden || !e.hidden) ...[
          if (e.command != null)
            LogLine('\$ ${e.command}', time: e.at == null ? null : time.format(e.at!), command: true),
          if (e.output.isNotEmpty)
            LogLine(e.output, time: e.at == null ? null : time.format(e.at!), error: e.error && !e.hidden),
        ],
    ];
  }

  /// What is on screen: the lines that match the search.
  String get _text {
    final q = _query.toLowerCase();
    return [
      for (final l in _lines)
        if (l.text.toLowerCase().contains(q)) [?l.time, l.text].join('  '),
    ].join('\n');
  }

  Future<void> _share() async {
    final yes = await confirmAction(
      context,
      title: 'Share this log?',
      text: 'A build log can contain passwords or other secrets. Check it before you send it to anyone.',
      button: 'Share',
    );
    if (yes == null || !mounted) return;
    final box = _shareKey.currentContext?.findRenderObject() as RenderBox?;
    final name = 'deployment-${widget.detail.deployment.uuid}.txt';
    await runAction(context, () async {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(utf8.encode(_text), mimeType: 'text/plain')],
          fileNameOverrides: [name],
          // A tablet needs to know where to point the share panel.
          sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.detail.logs == null) {
      return const SingleChildScrollView(
        child: EmptyState(
          icon: LucideIcons.lock,
          title: 'Logs are hidden',
          text:
              'Your token may not read sensitive data. Connect with a token that has read:sensitive to see build logs.',
        ),
      );
    }
    final any = _lines.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          child: Row(
            children: [
              Expanded(
                child: SearchField(hint: 'Find in logs', onChanged: (v) => setState(() => _query = v.trim())),
              ),
              AppIconButton(
                _hidden ? LucideIcons.eye : LucideIcons.eyeOff,
                label: _hidden ? 'Hide debug lines' : 'Show debug lines',
                color: _hidden ? context.c.accentText : null,
                onPressed: () => setState(() {
                  _hidden = !_hidden;
                  _lines = _build();
                }),
              ),
              AppIconButton(
                LucideIcons.copy,
                label: 'Copy log',
                onPressed: any ? () => copyText(context, _text, what: 'Log copied') : null,
              ),
              AppIconButton(LucideIcons.share2, key: _shareKey, label: 'Share log', onPressed: any ? _share : null),
            ],
          ),
        ),
        Expanded(
          child: LogView(
            lines: _lines,
            query: _query,
            emptyText: widget.detail.deployment.status == 'queued' ? 'Waiting to start.' : 'No log lines yet.',
          ),
        ),
      ],
    );
  }
}
