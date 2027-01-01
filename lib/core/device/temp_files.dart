import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Logs and backups can hold secrets, so copies of them in the app's temporary folder are removed again.

const _ours = 'deckhand';

/// What the share panel and the file picker leave behind, next to our own folder.
const _plugins = ['share_plus', 'file_picker'];

/// Writes [text] to a file called [name] for as long as [use] runs, for example to share it.
Future<T> withTempFile<T>(String name, String text, Future<T> Function(String path) use) async {
  final ours = Directory('${(await getTemporaryDirectory()).path}/$_ours');
  await ours.create(recursive: true);
  // A folder for each, so that two with the same name don't get in each other's way.
  final folder = await ours.createTemp();
  try {
    final file = File('${folder.path}/${name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}');
    await file.writeAsString(text, flush: true);
    return await use(file.path);
  } finally {
    await _delete(folder);
  }
}

/// Removes the copies that picking a file made. Call it when the file has been sent, or isn't wanted any more.
Future<void> clearPickedFiles() async {
  try {
    await FilePicker.clearTemporaryFiles();
  } catch (_) {
    // Tried again at the next start.
  }
}

/// Removes everything that was left behind. Runs at each start and when signing out. Never fails.
Future<void> wipeTempFiles() async {
  await clearPickedFiles();
  try {
    final temp = (await getTemporaryDirectory()).path;
    for (final name in const [_ours, ..._plugins]) {
      await _delete(Directory('$temp/$name'));
    }
  } catch (_) {
    // Tried again at the next start.
  }
}

Future<void> _delete(Directory folder) async {
  try {
    if (await folder.exists()) await folder.delete(recursive: true);
  } on FileSystemException catch (_) {
    // Tried again at the next start.
  }
}
