import 'checks.dart';

/// A command that fits one of the forms below, and nothing more.
class SafeCommand {
  const SafeCommand(this.words, this.about, {required this.changes, this.container});
  final List<String> words;

  /// What it does, in the app's own words.
  final String about;
  final bool changes;

  /// The container it is about. It has to belong to something that Ask may read.
  final String? container;
  String get text => words.join(' ');
}

typedef CommandForm = ({String example, String about, RegExp form, bool changes});

const _name = r'(?<container>[A-Za-z0-9][A-Za-z0-9_.-]{0,127})';
CommandForm _form(String example, String about, String form, {bool changes = false}) =>
    (example: example, about: about, form: RegExp('^$form\$'), changes: changes);

/// The whole list. Left out on purpose: anything that shows variables or the arguments of programs, reads files,
/// uses the network, or removes containers, volumes or data.
final List<CommandForm> commandForms = [
  _form('df -h', 'Shows how full the disks are', r'df( -h| -i| -hT)?'),
  _form('free -m', 'Shows the memory in use', r'free( -h| -m)?'),
  _form('uptime', 'Shows the load and how long the server is up', 'uptime'),
  _form('uname -a', 'Shows the version of the system', 'uname -a'),
  _form('lsblk', 'Lists the disks', 'lsblk'),
  _form('vmstat 1 3', 'Watches processor, memory and disk for some seconds', r'vmstat 1 [2-5]'),
  _form(
    'ps -eo pid,pcpu,pmem,etime,comm --sort=-pmem',
    'Lists programs by what they use',
    r'ps -eo pid,pcpu,pmem,etime,comm --sort=-(pcpu|pmem)',
  ),
  _form('ss -tln', 'Lists the ports that are open', 'ss -tln'),
  _form(
    'du -xh --max-depth=1 /var/lib',
    'Shows what fills a folder',
    r'du -xh --max-depth=1 /(var|var/lib|var/lib/docker|var/log|home|opt|data)',
  ),
  _form(
    'systemctl is-active docker',
    'Tells whether a system service runs',
    r'systemctl is-active [a-z0-9][a-z0-9_-]{0,60}',
  ),
  _form('systemctl --failed --no-pager', 'Lists system services that failed', r'systemctl --failed --no-pager'),
  _form(
    'journalctl -u docker -n 100 --no-pager',
    "Shows the log of Docker or the tunnel",
    r'journalctl -u (docker|containerd|cloudflared) -n [1-9]\d{0,2} --no-pager',
  ),
  _form('docker ps -a', 'Lists the containers', r'docker ps( -a)?( -s)?'),
  _form('docker stats --no-stream', 'Shows what each container uses', r'docker stats --no-stream'),
  _form('docker images', 'Lists the images', 'docker images'),
  _form('docker system df', 'Shows what Docker keeps on the disk', r'docker system df'),
  _form('docker volume ls', 'Lists the volumes', r'docker volume ls'),
  _form('docker network ls', 'Lists the networks', r'docker network ls'),
  _form('docker port NAME', 'Shows the ports of a container', 'docker port $_name'),
  _form(
    'docker logs --tail 200 NAME',
    'Shows the last lines a container wrote',
    r'docker logs --tail [1-9]\d{0,2}( --since [1-9]\d{0,2}[mh])? '
        '$_name',
  ),
  _form(
    'docker restart NAME',
    'Restarts a container. It is away for some seconds.',
    'docker restart $_name',
    changes: true,
  ),
  _form(
    'docker image prune -f',
    'Deletes image layers that nothing uses. Versions of apps stay.',
    r'docker image prune -f',
    changes: true,
  ),
  _form(
    'docker builder prune -f --filter until=168h',
    'Deletes build files that were not used for a while. The next builds may take longer.',
    r'docker builder prune -f --filter until=([2-9]\d|[1-9]\d\d)h',
    changes: true,
  ),
];

/// Throws unless the whole text is one of the forms.
SafeCommand readCommand(String raw) {
  var s = raw.trim();
  // No quotes, pipes, semicolons, dollar signs, line breaks or anything else that a shell gives a meaning.
  if (s.length > 250 || !RegExp(r'^[A-Za-z0-9 _./:=%,-]+$').hasMatch(s)) {
    throw const CheckException('Only one plain command is allowed, without pipes, quotes or other signs.');
  }
  s = s.replaceAll(RegExp(' +'), ' ').replaceFirst(RegExp('^sudo '), '');
  for (final f in commandForms) {
    final m = f.form.firstMatch(s);
    if (m == null) continue;
    return SafeCommand(
      s.split(' '),
      f.about,
      changes: f.changes,
      container: m.groupNames.contains('container') ? m.namedGroup('container') : null,
    );
  }
  throw const CheckException("This command isn't on the list of allowed commands, so it can't be run.");
}
