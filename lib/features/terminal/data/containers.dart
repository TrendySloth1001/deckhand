import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/ssh/ssh.dart';
import '../../../core/ssh/ssh_commands.dart';
import '../../../core/ssh/ssh_pool.dart';
import '../../../core/ssh/usage_parser.dart';

class RunningContainer {
  const RunningContainer({required this.name, this.image, this.status});
  final String name;
  final String? image, status;
}

/// The answer to `listContainersCommand`. A name that Docker itself wouldn't allow is left out.
List<RunningContainer> parseContainers(String out) => [
  for (final j in jsonLines(out))
    if (j.str('Names')?.split(',').first case final String name when isContainerName(name))
      RunningContainer(name: name, image: j.str('Image'), status: j.str('Status')),
]..sort((a, b) => a.name.compareTo(b.name));

final runningContainersProvider = FutureProvider.autoDispose.family<List<RunningContainer>, String>((ref, uuid) async {
  final lease = await ref.watch(sshConnectionProvider(uuid)).open();
  try {
    final r = await lease.connection.run(listContainersCommand);
    if (r.exitCode != 0) {
      throw const SshException(SshErrorKind.refused, "Docker didn't answer. Check that this user may run docker.");
    }
    return parseContainers(r.stdout);
  } finally {
    lease.release();
  }
});
