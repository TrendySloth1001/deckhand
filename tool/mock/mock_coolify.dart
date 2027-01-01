import 'dart:async';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

import 'src/areas/applications.dart';
import 'src/areas/cloud_providers.dart';
import 'src/areas/databases.dart';
import 'src/areas/deployments.dart';
import 'src/areas/git_sources.dart';
import 'src/areas/projects.dart';
import 'src/areas/servers.dart';
import 'src/areas/services.dart';
import 'src/areas/settings.dart';
import 'src/areas/shared/dns.dart';
import 'src/areas/shared/envs.dart';
import 'src/areas/shared/moves.dart';
import 'src/areas/shared/secret_manager.dart';
import 'src/areas/shared/storages.dart';
import 'src/areas/shared/tags.dart';
import 'src/areas/shared/tasks.dart';
import 'src/areas/shared/vulnerabilities.dart';
import 'src/areas/system.dart';
import 'src/core/api.dart' show Api;
import 'src/core/store.dart';
import 'src/data/seed.dart';

/// A pretend Coolify with made-up data, for development and tests. Every instance has
/// its own state, which is gone when it stops.
class MockCoolify {
  MockCoolify._(this._server, this._store, this.url);

  /// A token with every ability.
  static const rootToken = '1|mock-root';

  /// A token that can only read, without secrets.
  static const readToken = '2|mock-read';

  /// A token that can read, write and deploy, without secrets.
  static const deployToken = '3|mock-noread-sensitive';

  final HttpServer _server;
  final Store _store;

  /// The address without `/api/v1`, for example `http://127.0.0.1:8799`.
  final String url;

  int get port => _server.port;

  /// Starts a server; port 0 takes a free one. Every answer waits for [latency].
  /// Deployments and status changes run [speed] times faster than normal.
  static Future<MockCoolify> start({
    int port = 0,
    String host = '127.0.0.1',
    Duration latency = Duration.zero,
    double speed = 1,
  }) async {
    final store = Store(speed: speed);
    seed(store);
    final api = Api();
    for (final register in [
      registerSystem,
      registerProjects,
      registerServers,
      registerApplications,
      registerDatabases,
      registerServices,
      registerDeployments,
      registerSettings,
      registerGitSources,
      registerCloudProviders,
      registerEnvs,
      registerStorages,
      registerTasks,
      registerTags,
      registerDns,
      registerSecretManager,
      registerVulnerabilities,
      registerMoves,
    ]) {
      register(api);
    }
    final handler = const Pipeline()
        .addMiddleware(_crossOrigin)
        .addMiddleware(
          (inner) => (request) async {
            if (latency > Duration.zero) await Future<void>.delayed(latency);
            return inner(request);
          },
        )
        .addHandler(api.build(store).call);
    final server = await shelf_io.serve(handler, host, port);
    return MockCoolify._(server, store, 'http://$host:${server.port}');
  }

  Future<void> stop() async {
    _store.dispose();
    await _server.close(force: true);
  }

  /// Lets the app run in a browser on another port.
  static Handler _crossOrigin(Handler inner) => (request) async {
    const headers = {
      'access-control-allow-origin': '*',
      'access-control-allow-methods': '*',
      'access-control-allow-headers': 'authorization, content-type, accept',
    };
    if (request.method == 'OPTIONS') return Response(204, headers: headers);
    return (await inner(request)).change(headers: headers);
  };
}
