/// Where the Ask feature keeps things on the phone. Signing out uses this to clear them.
abstract final class AskStorage {
  /// In the secure storage.
  static const key = 'ask.key.v1';
  static String history(String connection) => 'ask.history.$connection';

  /// In the plain settings: only ids, never a secret.
  static String leftOut(String connection) => 'ask.leftOut.$connection';
}
