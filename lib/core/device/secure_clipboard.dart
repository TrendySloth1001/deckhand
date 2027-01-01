import 'dart:async';

import 'package:flutter/services.dart';

import 'phone_channel.dart';

const clipboardTime = Duration(minutes: 1);

/// Copies a password or key. It stays out of clipboard previews, keyboard histories and other devices,
/// and is removed after [clipboardTime], unless something else was copied since.
///
/// An iPhone removes it by itself, whatever the app is doing. Android doesn't let an app look at the clipboard
/// while another app is in front, so there it is removed when Deckhand is opened again.
Future<void> copySensitive(String text) async {
  if (hasPhoneChannel) {
    try {
      await phoneChannel.invokeMethod<void>('copySensitive', {'text': text, 'seconds': clipboardTime.inSeconds});
      return;
    } on MissingPluginException catch (_) {
      // Copied the plain way below.
    } on PlatformException catch (_) {}
  }
  await Clipboard.setData(ClipboardData(text: text));
  Timer(clipboardTime, () async {
    final now = await Clipboard.getData(Clipboard.kTextPlain);
    if (now?.text == text) await Clipboard.setData(const ClipboardData(text: ''));
  });
}
