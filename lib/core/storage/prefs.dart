import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Plain settings such as the theme. Never put a secret here; see secure_store.dart.
final prefsProvider = Provider<SharedPreferences>((_) => throw UnimplementedError('Set in main()'));
