import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../core/ssh/ssh.dart';
import '../../../core/ssh/ssh_commands.dart';
import '../../../core/ssh/usage_parser.dart';
import '../../dashboard/data/deployments.dart';
import '../../servers/data/system_specs.dart';
import '../../shared_resource/data/envs.dart';
import '../../shared_resource/shared_resource.dart';
import 'redact.dart';

/// Something that was read, exactly as it was sent: already without secrets.
@immutable
class AskSource {
  const AskSource(this.id, this.title, this.lines, {this.route});

  /// Such as S2. The answer points at it.
  final String id;
  final String title;
  final List<String> lines;

  /// Where to see all of it.
  final String? route;

  String get text => [for (final (i, l) in lines.indexed) '${i + 1}| $l'].join('\n');
}

/// A page of the app that an answer points to.
@immutable
class AskLink {
  const AskLink(this.name, this.route);
  final String name, route;
}

/// A check that couldn't be done, in words for both the person and the answer.
class CheckException implements Exception {
  const CheckException(this.message);
  final String message;
}

/// What the checks may use. It has no way to change anything: it only reads from Coolify,
/// and only runs the commands named here.
class CheckAccess {
  const CheckAccess({required this.get, required this.run});

  /// Reads one address of Coolify.
  final Future<Object?> Function(String path, {Map<String, dynamic>? query}) get;

  /// Runs one of the fixed commands of ssh_commands.dart on a server.
  final Future<SshResult> Function(String serverUuid, String command) run;
}

typedef _Check = ({String name, String title, String about, String? of, String? ofAbout});

/// The whole list. Nothing outside it can be asked for.
const List<_Check> _checks = [
  (
    name: 'list_resources',
    title: 'Apps and servers',
    about:
        'Every app, database, service and server with its uuid and status. Use it to find a uuid or something related.',
    of: null,
    ofAbout: null,
  ),
  (
    name: 'resource_details',
    title: 'Settings and status',
    about: 'Settings of one app, database or service: source, build, health check, limits and restarts.',
    of: 'resource_uuid',
    ofAbout: 'uuid of an app, database or service',
  ),
  (
    name: 'recent_deployments',
    title: 'Last deployments',
    about: 'The last 10 deployments of an app, with uuid, result, time taken and commit message.',
    of: 'resource_uuid',
    ofAbout: 'uuid of an app',
  ),
  (
    name: 'deployment_log',
    title: 'Deployment log',
    about: 'The end of the log of one deployment, including the build.',
    of: 'deployment_uuid',
    ofAbout: 'uuid of a deployment',
  ),
  (
    name: 'runtime_log',
    title: 'Running log',
    about: 'The last lines that an app, database or service itself wrote. It exists only while it runs.',
    of: 'resource_uuid',
    ofAbout: 'uuid of an app, database or service',
  ),
  (
    name: 'variable_names',
    title: 'Names of variables',
    about: 'Only the names of the environment variables of an app, database or service. Values are never available.',
    of: 'resource_uuid',
    ofAbout: 'uuid of an app, database or service',
  ),
  (
    name: 'container_states',
    title: 'Containers and restarts',
    about:
        'Every container on a server: state, exit code, whether it was killed for lack of memory, restarts, health and memory limit.',
    of: 'server_uuid',
    ofAbout: 'uuid of a server',
  ),
  (
    name: 'server_usage',
    title: 'Processor, memory and disk',
    about: 'What a server uses right now, and the containers that use the most memory.',
    of: 'server_uuid',
    ofAbout: 'uuid of a server',
  ),
  (
    name: 'server_specs',
    title: 'What the server is made of',
    about: 'Processor threads, memory, swap, disks and system of a server.',
    of: 'server_uuid',
    ofAbout: 'uuid of a server',
  ),
];

/// As the Messages API wants them. Always the same text, which keeps repeated questions cheap.
final List<Json> checkTools = [
  for (final c in _checks)
    {
      'name': c.name,
      'description': c.about,
      'eager_input_streaming': true,
      'input_schema': {
        'type': 'object',
        'properties': {
          if (c.of != null) c.of!: {'type': 'string', 'description': c.ofAbout},
        },
        'required': [?c.of],
        'additionalProperties': false,
      },
    },
];

String checkTitle(String name) => _checks.where((c) => c.name == name).firstOrNull?.title ?? 'Unknown check';

/// Coolify's ids. Checked before one becomes part of an address, on top of being on the list.
final _uuid = RegExp(r'^[A-Za-z0-9-]{8,64}$');

class AskChecks {
  AskChecks(this._access, {required this.leftOut, Redactor? redactor}) : redactor = redactor ?? Redactor();
  final CheckAccess _access;

  /// Resources that are never read, by uuid.
  final Set<String> leftOut;
  final Redactor redactor;

  static const maxLines = 250, maxLine = 500;
  final _learned = <String>{};
  final sources = <AskSource>[];
  List<Json>? _all, _servers;

  Future<AskSource> run(String name, Object? input) async {
    final check = _checks.where((c) => c.name == name).firstOrNull;
    if (check == null) throw const CheckException('There is no such check.');
    if (input is! Map || input.keys.any((k) => k != check.of)) {
      throw const CheckException('That check was asked wrongly.');
    }
    final of = check.of == null ? '' : input[check.of];
    if (of is! String || (check.of != null && !_uuid.hasMatch(of))) {
      throw const CheckException('That check needs a valid uuid. Get one from list_resources or recent_deployments.');
    }
    try {
      final (lines, title, route) = await switch (name) {
        'list_resources' => _list(),
        'resource_details' => _details(of),
        'recent_deployments' => _deployments(of),
        'deployment_log' => _deployLog(of),
        'runtime_log' => _runtimeLog(of),
        'variable_names' => _variables(of),
        'container_states' => _containers(of),
        'server_usage' => _usage(of),
        _ => _specs(of),
      };
      return keep(title == null ? check.title : '${check.title}, $title', lines, route: route);
    } on ApiException catch (e) {
      throw CheckException(switch (e.kind) {
        ApiErrorKind.forbidden =>
          'The Coolify token on this phone may not read this. Logs need the read:sensitive permission.',
        // Coolify's own words can quote anything, and the address is nobody's business.
        ApiErrorKind.notFound => "Coolify doesn't have this, or nothing is running to read it from.",
        ApiErrorKind.offline || ApiErrorKind.timeout => "Coolify didn't answer.",
        _ when e.status == 400 => 'Nothing is running to read this from.',
        _ => "Coolify couldn't give this.",
      });
    } on SshException catch (e) {
      throw CheckException(
        e.kind == SshErrorKind.notSetUp
            ? "SSH isn't set up for this server on this phone, so this can't be read."
            : "This phone couldn't read from the server over SSH.",
      );
    }
  }

  /// The one way out: everything that is read passes here, whatever it is.
  AskSource keep(String title, List<String> lines, {String? route}) {
    final source = AskSource('S${sources.length + 1}', redactor.line1(title), [
      for (final l in redactor.lines(lines.length > maxLines + 10 ? _tail(lines) : lines))
        l.length > maxLine ? '${l.substring(0, maxLine)} …' : l,
    ], route: route);
    sources.add(source);
    return source;
  }

  /// Whose container this is. Containers that belong to nothing on the list, such as Coolify's own, are nobody's.
  Future<ResourceRef> ownerOf(String container) async {
    final r = (await _resources()).where((r) => container.contains(r.str('uuid')!)).firstOrNull;
    if (r == null || (await namer())(container) == null) {
      throw const CheckException(
        'Only containers of your own apps, databases and services are allowed, and none that is left out.',
      );
    }
    return resource(r.str('uuid')!);
  }

  /// What a setting is now, for showing next to the new value.
  Future<String?> settingOf(ResourceRef r, String key) async => '${(await _object(r.api))[key] ?? ''}';

  /// Drops every line that names something that is left out.
  Future<List<String>> withoutLeftOut(List<String> lines) async {
    final name = await namer();
    return [
      for (final l in lines)
        if (name(l) != null) l,
    ];
  }

  /// Something to open from an answer. Null when there is no such thing, or it is left out.
  AskLink? link(String uuid) {
    if (leftOut.contains(uuid)) return null;
    if (_all?.where((r) => r.str('uuid') == uuid).firstOrNull case final j?) {
      final r = ResourceRef(kind: _kindOf(j), uuid: uuid, name: j.str('name') ?? 'Resource');
      return AskLink(r.name, resourceRouteOf(r));
    }
    if (_servers?.where((s) => s.str('uuid') == uuid).firstOrNull case final s?) {
      return AskLink(s.str('name') ?? 'Server', Routes.server(uuid));
    }
    return null;
  }

  Future<List<Json>> _resources() async => _all ??= [
    for (final j in jsonList(await _access.get('/resources')))
      if (j.str('uuid') != null) j,
  ];

  Future<List<Json>> _serverList() async => _servers ??= jsonList(await _access.get('/servers'));

  static ResourceKind _kindOf(Json j) => ResourceItem.fromJson(j, j.str('type') ?? 'application').kind;

  /// Only what is on the list and not left out.
  Future<ResourceRef> resource(String uuid) async {
    if (leftOut.contains(uuid)) throw const CheckException('The owner left this one out. It is never read.');
    final j = (await _resources()).where((r) => r.str('uuid') == uuid).firstOrNull;
    if (j == null) throw const CheckException('There is no app, database or service with this uuid.');
    return ResourceRef(kind: _kindOf(j), uuid: uuid, name: j.str('name') ?? 'Resource');
  }

  Future<String> server(String uuid) async {
    final j = (await _serverList()).where((s) => s.str('uuid') == uuid).firstOrNull;
    if (j == null) throw const CheckException('There is no server with this uuid.');
    return j.str('name') ?? 'Server';
  }

  Future<Json> _object(String path, {Map<String, dynamic>? query}) async =>
      switch (await _access.get(path, query: query)) {
        final Map m => Map<String, dynamic>.from(m),
        _ => <String, dynamic>{},
      };

  /// Before a log is read, its secrets are looked up so that they can be hidden. If that fails, nothing is sent.
  Future<void> learn(ResourceRef r) async {
    if (!_learned.add(r.uuid)) return;
    try {
      final j = await _object(r.api);
      redactor.learnFields(j);
      for (final part in [...j.objects('applications'), ...j.objects('databases')]) {
        redactor.learnFields(part);
      }
      redactor.learnVariables([
        for (final e in jsonList(await _access.get(EnvScope.resource(r).path)))
          for (final field in const ['value', 'real_value']) (e.str('key') ?? '', e.str(field)),
      ]);
    } catch (_) {
      _learned.remove(r.uuid);
      throw const CheckException("The secrets to hide couldn't be looked up first, so the log wasn't read.");
    }
  }

  List<String> _tail(List<String> lines) => lines.length <= maxLines
      ? lines
      : ['(${lines.length - maxLines} earlier lines left out)', ...lines.skip(lines.length - maxLines)];

  Future<(List<String>, String?, String?)> _list() async {
    final servers = await _serverList(), resources = await _resources();
    return (
      [
        for (final s in servers)
          'server | ${s.str('name')} | ${s.str('uuid')} | ${(s.boolean('is_reachable') ?? s.object('settings')?.boolean('is_reachable')) == false ? 'not reachable' : 'reachable'}',
        for (final r in resources)
          if (!leftOut.contains(r.str('uuid')))
            '${_kindOf(r).name} | ${r.str('name')} | ${r.str('uuid')} | ${r.str('status') ?? 'unknown'}'
                '${r.object('destination')?.object('server')?.str('name') is String ? ' | on ${r.object('destination')!.object('server')!.str('name')}' : ''}',
      ],
      null,
      Routes.apps,
    );
  }

  /// Named one by one, so that a new field of Coolify is never sent by accident.
  static const _fields = [
    'status',
    'build_pack',
    'git_repository',
    'git_branch',
    'base_directory',
    'publish_directory',
    'dockerfile_location', //
    'docker_compose_location',
    'docker_registry_image_name',
    'docker_registry_image_tag',
    'image',
    'service_type',
    'fqdn',
    'ports_exposes', 'ports_mappings', 'is_public', 'install_command', 'build_command', 'start_command',
    'health_check_enabled', 'health_check_path', 'health_check_port', 'health_check_interval', 'health_check_timeout',
    'health_check_retries', 'health_check_start_period', 'limits_memory', 'limits_memory_swap', 'limits_cpus',
    'restart_count', 'last_restart_type', 'last_restart_at', 'last_online_at', 'started_at', 'created_at', 'updated_at',
  ];

  Future<(List<String>, String?, String?)> _details(String uuid) async {
    final r = await resource(uuid);
    await learn(r);
    final j = await _object(r.api);
    return (
      [
        'name: ${r.name}',
        'kind: ${r.kind.name}',
        for (final f in _fields)
          if (j[f] != null && j[f] is! Map && j[f] is! List && '${j[f]}'.isNotEmpty) '$f: ${j[f]}',
        for (final p in [...j.objects('applications'), ...j.objects('databases')])
          'part: ${p.str('name')}, ${p.str('status') ?? 'unknown'}, image ${p.str('image') ?? 'unknown'}',
      ],
      r.name,
      resourceRouteOf(r),
    );
  }

  Future<(List<String>, String?, String?)> _deployments(String uuid) async {
    final r = await resource(uuid);
    if (r.kind != ResourceKind.application) throw const CheckException('Only apps have deployments.');
    final j = await _object('/deployments/applications/$uuid', query: {'skip': 0, 'take': 10});
    return (
      [
        for (final x in j.objects('deployments'))
          () {
            final d = Deployment.fromJson(x, appUuid: uuid);
            return '${d.uuid} | ${d.status} | ${dateTime(d.createdAt)} | took ${duration(d.took)} | ${d.source} | ${shortCommit(d.commit)} ${d.what}';
          }(),
      ],
      r.name,
      Routes.application(uuid, tab: 'deployments'),
    );
  }

  Future<(List<String>, String?, String?)> _deployLog(String uuid) async {
    final j = await _object('/deployments/$uuid');
    final d = Deployment.fromJson(j);
    // Without knowing whose it is, it could belong to something that was left out.
    if (d.appUuid == null) {
      throw const CheckException("It isn't clear which app this deployment belongs to, so it wasn't read.");
    }
    final r = await resource(d.appUuid!);
    if (!j.containsKey('logs')) {
      throw const CheckException(
        'The Coolify token on this phone may not read logs. They need the read:sensitive permission.',
      );
    }
    await learn(r);
    return (
      [
        'status: ${d.status}, started ${dateTime(d.createdAt)}, took ${duration(d.took)}, ${d.what}',
        ..._tail([
          for (final e in parseDeployLogs(j.str('logs')))
          // Coolify hides commands that can hold the values of variables. What they printed is the build itself.
          ...[
            if (e.command != null && !e.hidden) '\$ ${e.command}',
            for (final l in const LineSplitter().convert(e.output))
              if (l.trim().isNotEmpty) e.error ? 'stderr: $l' : l,
          ],
        ]),
      ],
      r.name,
      Routes.deployment(uuid),
    );
  }

  Future<(List<String>, String?, String?)> _runtimeLog(String uuid) async {
    final r = await resource(uuid);
    await learn(r);
    final lines = <String>[];
    if (r.kind == ResourceKind.service) {
      // A service has a log for each part.
      final j = await _object(r.api);
      for (final (kind, p) in [
        for (final p in j.objects('applications')) ('applications', p),
        for (final p in j.objects('databases')) ('databases', p),
      ].take(4)) {
        final part = p.str('uuid');
        if (part == null || !_uuid.hasMatch(part) || leftOut.contains(part)) continue;
        try {
          final log = await _object('${r.api}/$kind/$part/logs', query: {'lines': 60, 'show_timestamps': 'true'});
          lines
            ..add('--- ${p.str('name')}')
            ..addAll(const LineSplitter().convert(log.str('logs') ?? ''));
        } on ApiException catch (e) {
          if (e.kind == ApiErrorKind.forbidden || e.kind == ApiErrorKind.unauthenticated) rethrow;
          lines.add('--- ${p.str('name')}: not running');
        }
      }
    } else {
      final log = await _object('${r.api}/logs', query: {'lines': maxLines, 'show_timestamps': 'true'});
      lines.addAll(const LineSplitter().convert(log.str('logs') ?? ''));
    }
    return (
      lines.every((l) => l.trim().isEmpty) ? ['(the log is empty)'] : _tail(lines),
      r.name,
      resourceRouteOf(r, tab: 'logs'),
    );
  }

  Future<(List<String>, String?, String?)> _variables(String uuid) async {
    final r = await resource(uuid);
    final names = {for (final e in jsonList(await _access.get(EnvScope.resource(r).path))) ?e.str('key')};
    return (names.isEmpty ? ['(no variables)'] : names.toList(), r.name, resourceRouteOf(r, tab: 'environment'));
  }

  /// Containers of something that was left out don't show up at all.
  Future<String? Function(String container)> namer() async {
    final all = await _resources();
    final out = [
      for (final r in all)
        if (leftOut.contains(r.str('uuid'))) ...[
          r.str('uuid')!,
          if ((r.str('name') ?? '').length > 3) r.str('name')!.toLowerCase(),
        ],
      // Parts of a service that are not on the list themselves.
      ...leftOut,
    ];
    return (String container) {
      final c = container.toLowerCase();
      if (out.any((o) => c.contains(o.toLowerCase()))) return null;
      final owner = all.where((r) => container.contains(r.str('uuid')!)).firstOrNull;
      return owner == null ? container : '${owner.str('name')} ($container)';
    };
  }

  Future<(List<String>, String?, String?)> _containers(String uuid) async {
    final name = await server(uuid), of = await namer();
    final r = await _access.run(uuid, containerStatesCommand);
    final row = RegExp(
      r'^/?([A-Za-z0-9][\w.-]*)\|([a-z]+)\|(-?\d+)\|(true|false)\|(\d+)\|([0-9TZ:.+-]+)\|([0-9TZ:.+-]+)\|([a-z]*)\|(\d+)$',
    );
    final lines = <String>[];
    for (final l in const LineSplitter().convert(r.stdout)) {
      final m = row.firstMatch(l.trim());
      if (m == null) continue;
      final c = of(m[1]!);
      if (c == null) continue;
      final running = m[2] == 'running', memory = int.tryParse(m[9]!) ?? 0;
      lines.add(
        [
          c,
          m[2]!,
          if (!running) 'exit code ${m[3]}',
          if (m[4] == 'true') 'killed for lack of memory',
          'restarted ${m[5]} times',
          running ? 'started ${m[6]!.split('.').first}' : 'stopped ${m[7]!.split('.').first}',
          if (m[8]!.isNotEmpty) 'health ${m[8]}',
          memory == 0 ? 'no memory limit' : 'memory limit ${bytes(memory)}',
        ].join(' | '),
      );
    }
    if (lines.isEmpty) {
      throw const CheckException('The server showed no containers. The SSH user may not be allowed to use Docker.');
    }
    return (lines, name, Routes.server(uuid));
  }

  Future<(List<String>, String?, String?)> _usage(String uuid) async {
    final name = await server(uuid), of = await namer();
    final u = parseServerUsage(
      (await _access.run(uuid, serverUsageCommand(twice: true))).stdout,
      at: DateTime.now(),
    ).usage;
    final containers = parseContainerUsage((await _access.run(uuid, containerUsageCommand)).stdout)
      ..sort((a, b) => (b.memUsed ?? 0).compareTo(a.memUsed ?? 0));
    String part(int? used, int? total) => used == null || total == null || total == 0
        ? 'unknown'
        : '${bytes(used)} of ${bytes(total)} (${percent(used * 100 / total)})';
    return (
      [
        'processor: ${percent(u.cpuPercent)}, load ${u.load1 ?? 'unknown'}',
        'memory: ${part(u.memUsed, u.memTotal)}',
        'disk: ${part(u.diskUsed, u.diskTotal)}',
        if (u.uptime != null) 'up for ${duration(u.uptime)}',
        'containers by memory:',
        for (final c in containers.take(40))
          if (of(c.name) case final n?) '$n | memory ${bytes(c.memUsed)} | processor ${percent(c.cpuPercent)}',
      ],
      name,
      Routes.server(uuid),
    );
  }

  Future<(List<String>, String?, String?)> _specs(String uuid) async {
    final name = await server(uuid);
    final s = parseSystemSpecs((await _access.run(uuid, systemSpecsCommand)).stdout);
    return (
      [
        'kind: ${s.kind}${s.host == null ? '' : ' on ${s.host}'}',
        if (s.processor != null) 'processor: ${s.processor}',
        if (s.threads != null) 'threads: ${s.threads}',
        if (s.memTotal != null) 'memory: ${bytes(s.memTotal)}',
        if (s.swapTotal == null) 'swap: none' else 'swap: ${bytes(s.swapUsed)} of ${bytes(s.swapTotal)} used',
        if (s.diskReady != null)
          'disk: ${bytes(s.diskUsed)} of ${bytes(s.diskReady)} used, drives ${bytes(s.diskGiven)}',
        if (s.os != null) 'system: ${s.os}',
        if (s.docker != null) 'docker: ${s.docker}',
        'memory limits of containers together: ${bytes(s.memPromised)}, without a limit: ${s.unlimited}',
      ],
      name,
      Routes.server(uuid, tab: 'system'),
    );
  }
}

String resourceRouteOf(ResourceRef r, {String? tab}) => switch (r.kind) {
  ResourceKind.application => Routes.application(r.uuid, tab: tab),
  ResourceKind.database => Routes.database(r.uuid, tab: tab),
  ResourceKind.service => Routes.service(r.uuid, tab: tab),
};
