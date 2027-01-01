import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/device/secure_clipboard.dart';
import '../core/theme/app_colors.dart';
import 'buttons.dart';
import 'sheets.dart';

/// Copies and says so. Set [secret] for passwords: the clipboard is then cleared again.
Future<void> copyText(BuildContext context, String text, {String what = 'Copied', bool secret = false}) async {
  if (secret) {
    await copySensitive(text);
  } else {
    await Clipboard.setData(ClipboardData(text: text));
  }
  // Android only lets the app clear it while the app is open.
  final cleared = defaultTargetPlatform == TargetPlatform.android ? 'in a minute, or when you come back to Deckhand' : 'in a minute';
  if (context.mounted) toast(context, secret ? '$what. Cleared from the clipboard $cleared.' : what);
}

/// Read-only code or configuration, with a copy button.
class CodeView extends StatelessWidget {
  const CodeView(this.code, {super.key, this.maxHeight = 320, this.copyable = true, this.secret = false});
  final String code;
  final double maxHeight;
  final bool copyable;

  /// Set for code that can hold passwords, so a copy is treated as one.
  final bool secret;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Stack(children: [
      Container(
        width: double.infinity,
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(color: c.control, border: Border.all(color: c.wellBorder), borderRadius: BorderRadius.circular(8)),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(10, 10, copyable ? 44 : 10, 10),
          child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: SelectableText(code, style: context.t.code)),
        ),
      ),
      if (copyable) Positioned(right: 0, top: 0, child: AppIconButton(LucideIcons.copy, label: 'Copy', size: 15, onPressed: () => copyText(context, code, secret: secret))),
    ]);
  }
}
