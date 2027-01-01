/// Addresses used only inside this section. Others use Routes.terminal and Routes.shell.
abstract final class TerminalPaths {
  static String targets(String server) => '/terminal/$server/targets';
  static String setup(String server) => '/terminal/$server/setup';

  /// A terminal that is already open.
  static String session(String server, {String? container, required String session}) =>
      Uri(path: '/terminal/$server', queryParameters: {'container': ?container, 'session': session}).toString();
}
