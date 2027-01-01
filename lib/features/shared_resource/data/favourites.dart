import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session.dart';
import '../../../core/storage/prefs.dart';

/// The uuids of the apps pinned to Home, oldest first. Kept on this phone, apart for each Coolify.
final favouritesProvider = NotifierProvider<Favourites, List<String>>(Favourites.new);

class Favourites extends Notifier<List<String>> {
  String? _connection;
  String get _key => 'favourites.$_connection';

  @override
  List<String> build() {
    _connection = ref.watch(sessionProvider.select((s) => s.value?.active?.id));
    return _connection == null ? const [] : ref.watch(prefsProvider).getStringList(_key) ?? const [];
  }

  Future<void> toggle(String uuid) async {
    final next = state.contains(uuid)
        ? [
            for (final f in state)
              if (f != uuid) f,
          ]
        : [...state, uuid];
    state = next;
    await ref.read(prefsProvider).setStringList(_key, next);
  }
}
