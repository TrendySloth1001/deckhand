// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:io';

import 'mock_coolify.dart';

const _usage = '''
Starts a pretend Coolify with made-up data.

dart run tool/mock/server.dart [--port 8799] [--host 127.0.0.1] [--latency ms] [--speed 1]

  --port     Port to listen on.
  --host     Address to listen on; 0.0.0.0 lets a phone on the same network connect.
  --latency  Milliseconds every answer waits.
  --speed    How much faster than normal deployments and status changes run.
''';

Future<void> main(List<String> arguments) async {
  final options = <String, String>{};
  for (var i = 0; i < arguments.length; i++) {
    final argument = arguments[i];
    if (argument == '--help' || argument == '-h') return print(_usage);
    final parts = argument.split('=');
    final name = parts.first.replaceFirst('--', '');
    final value = parts.length > 1
        ? parts[1]
        : i + 1 < arguments.length
        ? arguments[++i]
        : '';
    if (!const {'port', 'host', 'latency', 'speed'}.contains(name) ||
        value.isEmpty ||
        name != 'host' && double.tryParse(value) == null) {
      stderr.writeln('Wrong option: $argument\n\n$_usage');
      exit(64);
    }
    options[name] = value;
  }
  final mock = await MockCoolify.start(
    port: int.parse(options['port'] ?? '8799'),
    host: options['host'] ?? '127.0.0.1',
    latency: Duration(milliseconds: int.parse(options['latency'] ?? '0')),
    speed: double.parse(options['speed'] ?? '1'),
  );
  print('Pretend Coolify on ${mock.url}');
  print('  ${MockCoolify.rootToken}               all abilities');
  print('  ${MockCoolify.readToken}               read');
  print('  ${MockCoolify.deployToken}   read, write and deploy, no secrets');
  print('Stop it with Ctrl+C.');
  final stop = Completer<void>();
  ProcessSignal.sigint.watch().listen((_) {
    if (!stop.isCompleted) stop.complete();
  });
  await stop.future;
  await mock.stop();
  exit(0);
}
