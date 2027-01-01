import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/device/temp_files.dart';

/// Shares [text] as a file called [name]. A log can hold secrets, so the file is deleted afterwards.
/// [from] is the button: a tablet needs to know where to point the share panel.
Future<void> shareLog(String text, {required String name, BuildContext? from}) async {
  final box = from?.findRenderObject() as RenderBox?;
  final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  await withTempFile(
    name,
    text,
    (path) => SharePlus.instance.share(
      ShareParams(
        files: [XFile(path, mimeType: 'text/plain')],
        sharePositionOrigin: origin,
      ),
    ),
  );
}
