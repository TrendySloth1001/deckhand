/// Addresses used only inside this section. Others use Routes.terminal and Routes.shell.
abstract final class TerminalPaths {
  static String targets(String server) => '/terminal/$server/targets';
  static String setup(String server) => '/terminal/$server/setup';

  /// Always a new terminal, even if one is open in the same place.
  static String another(String server, {String? container}) =>
      Uri(path: '/terminal/$server', queryParameters: {'container': ?container, 'new': '1'}).toString();

  /// A terminal that is already open.
  static String session(String server, {String? container, required String session}) =>
      Uri(path: '/terminal/$server', queryParameters: {'container': ?container, 'session': session}).toString();
}
