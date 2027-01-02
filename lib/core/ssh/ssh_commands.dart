/// Everything that is sent to a server as a command is written here, so it can be read and tested in one place.
/// A value only gets into a command after its check, and always quoted.
library;

// Docker's own rule for names. Dart's $ only matches the very end, so a trailing line break doesn't pass.
final _containerName = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,199}$');
final _userName = RegExp(r'^[a-zA-Z_][a-zA-Z0-9_.-]{0,31}$');
final _hostName = RegExp(
  r'^(?=.{1,253}$)[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?(\.[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?)*$',
);
final _publicKey = RegExp(r'^ssh-ed25519 [A-Za-z0-9+/]{68}$');

bool isContainerName(String s) => _containerName.hasMatch(s);
bool isUserName(String s) => _userName.hasMatch(s);

bool isHost(String s) {
  if (_hostName.hasMatch(s)) return true;
  if (!s.contains(':') || !RegExp(r'^[0-9a-fA-F:.]+$').hasMatch(s)) return false;
  try {
    Uri.parseIPv6Address(s);
    return true;
  } on FormatException {
    return false;
  }
}

/// One word for a POSIX shell, whatever it contains.
String shellQuote(String s) => "'${s.replaceAll("'", r"'\''")}'";

/// Runs [script] with sh, because the person's own login shell may be something else, such as fish.
String _inSh(String script) => 'sh -c ${shellQuote(script)}';

/// People other than root often need sudo to reach Docker. Sets $d to what goes in front of `docker`.
const _findDocker = r'if docker version >/dev/null 2>&1; then d=; else d="sudo -n"; fi';

String containerShellCommand(String container) {
  if (!isContainerName(container)) throw const FormatException("This container's name isn't valid.");
  const pick = 'if command -v bash >/dev/null 2>&1; then exec bash; else exec sh; fi';
  return _inSh(
    '$_findDocker; exec \$d docker exec -it -e TERM=xterm-256color ${shellQuote(container)} sh -c ${shellQuote(pick)}',
  );
}

final listContainersCommand = _inSh("$_findDocker; \$d docker ps --format '{{json .}}'");
final containerUsageCommand = _inSh("$_findDocker; \$d docker stats --no-stream --format '{{json .}}' 2>/dev/null");

/// One reading of the whole server. With [twice], the processor counters are read again after a second,
/// so that the first reading already has a percentage.
String serverUsageCommand({required bool twice}) => _inSh(
  [
    'export LC_ALL=C',
    if (twice) ...['echo @cpu0', 'head -n 1 /proc/stat', 'sleep 1'],
    'echo @cpu',
    'head -n 1 /proc/stat',
    'echo @memory',
    "grep -E '^(MemTotal|MemAvailable):' /proc/meminfo",
    'echo @disk',
    'df -kP /',
    'echo @load',
    'cat /proc/loadavg',
    'echo @uptime',
    'cat /proc/uptime',
    // The way to the internet, then the counters of every interface.
    'echo @net',
    r"grep -m 1 -E '^[^[:space:]]+[[:space:]]+00000000[[:space:]]' /proc/net/route || echo",
    'cat /proc/net/dev',
  ].join('; '),
);

/// What the server is made of. It only reads, and a part that a server doesn't have stays empty.
final systemSpecsCommand = _inSh(
  [
    'export LC_ALL=C',
    'exec 2>/dev/null',
    'echo @virt',
    'systemd-detect-virt',
    'echo @maker',
    'cat /sys/class/dmi/id/sys_vendor',
    'echo @product',
    'cat /sys/class/dmi/id/product_name',
    'echo @processor',
    "grep -m 1 -i '^model name' /proc/cpuinfo",
    'echo @threads',
    "grep -c '^processor' /proc/cpuinfo",
    'echo @cores',
    "lscpu -p=CORE,SOCKET | grep -v '^#' | sort -u | wc -l",
    'echo @memory',
    "grep -E '^(MemTotal|SwapTotal|SwapFree|Balloon):' /proc/meminfo",
    'echo @blocks',
    'cat /sys/devices/system/memory/block_size_bytes',
    'cat /sys/devices/system/memory/memory*/state | grep -cx online',
    'echo @disks',
    'lsblk -bdnP -o NAME,SIZE,ROTA,TYPE',
    'echo @drives',
    'df -kP',
    'echo @os',
    "grep '^PRETTY_NAME=' /etc/os-release",
    'echo @kernel',
    'uname -r',
    'echo @arch',
    'uname -m',
    'echo @name',
    'uname -n',
    'echo @zone',
    r"readlink -f /etc/localtime | sed -n 's#.*zoneinfo/##p'",
    'echo @docker',
    _findDocker,
    r"$d docker version --format '{{.Server.Version}}'",
    'echo @limits',
    r"$d docker ps -q | xargs -r $d docker inspect -f '{{.Name}} {{.HostConfig.Memory}} {{.HostConfig.NanoCpus}}'",
  ].join('; '),
);

/// How every container is doing, also the stopped ones. Only these fields are asked for, because the full answer
/// of `docker inspect` holds the values of variables.
final containerStatesCommand = _inSh(
  "$_findDocker; \$d docker ps -aq | xargs -r \$d docker inspect -f "
  "'{{.Name}}|{{.State.Status}}|{{.State.ExitCode}}|{{.State.OOMKilled}}|{{.RestartCount}}|{{.State.StartedAt}}|"
  "{{.State.FinishedAt}}|{{if .State.Health}}{{.State.Health.Status}}{{end}}|{{.HostConfig.Memory}}' 2>/dev/null",
);

/// A command that was checked word by word elsewhere. Each word is quoted, so the shell gives none of them a meaning.
String checkedCommand(List<String> words, {required int seconds}) {
  final rest = words.skip(1).map(shellQuote).join(' ');
  return words.first == 'docker'
      ? _inSh('export LC_ALL=C; $_findDocker; exec timeout $seconds \$d docker $rest')
      : _inSh('export LC_ALL=C; exec timeout $seconds ${shellQuote(words.first)} $rest');
}

String _keyText(String publicKey) {
  if (!_publicKey.hasMatch(publicKey)) throw const FormatException("This phone's key isn't valid.");
  return publicKey.split(' ').last;
}

/// For the owner to run on the server. It keeps what is already in the file, and running it again changes nothing.
/// `restrict,pty` leaves the key able to run commands and open a terminal, but not to forward ports or agents.
String allowKeyCommand(String publicKey) {
  final key = _keyText(publicKey);
  return _inSh(
    'umask 077; f=~/.ssh/authorized_keys; mkdir -p ~/.ssh && touch "\$f" && chmod 700 ~/.ssh && chmod 600 "\$f" && '
    '{ grep -qF "$key" "\$f" || printf "\\n%s\\n" "restrict,pty $publicKey deckhand" >> "\$f"; }',
  );
}

/// Takes the key out again. The file is only replaced when reading it worked, so other keys can't get lost.
String removeKeyCommand(String publicKey) {
  final key = _keyText(publicKey);
  return _inSh(
    'umask 077; f=~/.ssh/authorized_keys; [ -f "\$f" ] || exit 0; t=\$(mktemp) || exit 1; '
    'grep -vF "$key" "\$f" > "\$t"; [ \$? -le 1 ] && cat "\$t" > "\$f"; s=\$?; rm -f "\$t"; exit \$s',
  );
}
