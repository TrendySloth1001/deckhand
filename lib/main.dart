import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/device/temp_files.dart';
import 'core/storage/prefs.dart';
import 'core/storage/secure_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  // The iPhone's Keychain outlives a deleted app. Installing again must not bring an old token back.
  if (!(prefs.getBool('installed') ?? false)) {
    await const DeviceSecureStore().deleteAll('');
    await prefs.setBool('installed', true);
  }
  // Logs and backups that were being shared when the app was closed.
  unawaited(wipeTempFiles());
  runApp(ProviderScope(
    // Errors are shown with a Retry button instead of being retried unseen.
    retry: (_, _) => null,
    overrides: [prefsProvider.overrideWithValue(prefs)],
    child: const DeckhandApp(),
  ));
}
