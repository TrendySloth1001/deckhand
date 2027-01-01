/// "settings_updated" becomes "Settings updated".
String headline(String raw) {
  final words = raw.replaceAll(RegExp(r'[._-]+'), ' ').trim();
  return words.isEmpty ? raw : words[0].toUpperCase() + words.substring(1);
}
