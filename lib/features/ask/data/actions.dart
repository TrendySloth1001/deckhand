import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/router.dart';
import '../../../core/ssh/ssh.dart';
import '../../../core/ssh/ssh_commands.dart';
import '../../shared_resource/shared_resource.dart';
import 'checks.dart';
import 'commands.dart';
import 'settings.dart';

/// How a change reaches Coolify or a server. Only [AskActions] uses it.
class ActionAccess {
  const ActionAccess({required this.post, required this.patch, required this.run});
  final Future<Object?> Function(String path, {Map<String, dynamic>? query}) post;
  final Future<Object?> Function(String path, Json body) patch;
  final Future<SshResult> Function(String serverUuid, String command, Duration timeout) run;
}

/// It isn't known whether it happened, so nobody should just try again.
class UnsureException extends CheckException {
  const UnsureException()
    : super('The connection broke off, so it may or may not have happened. Check before trying again.');
}

/// One thing that Claude wants to do. Everything shown comes from the app, except [reason].
@immutable
class Plan {
  const Plan({
    required this.power,
    required this.verb,
    required this.target,
    required this.effect,
    required this.reason,
    required this.changes,
    required this.run,
    this.danger = false,
    this.command,
    this.value,
    this.before,
    this.edit,
  });
  final AskPower power;

  /// Such as "Restart", and what: "Shop".
  final String verb, target, effect, reason;

  /// False for a command that only looks.
  final bool changes;
  final bool danger;

  /// The exact command, or the new value of a setting with the old one.
  final String? command, value, before;

  /// The same plan with another command or value, checked just as strictly.
  final Future<Plan> Function(String text)? edit;

  /// Does it, and says what came of it.
  final Future<String> Function() run;
  String get editable => command ?? value ?? '';
}

const _verbs = {'deploy': 'Deploy', 'restart': 'Restart', 'start': 'Start', 'stop': 'Stop'};

typedef _Field = ({String title, bool app, RegExp form, String rule});
final Map<String, _Field> _fields = {
  'limits_memory': (
    title: 'Memory limit',
    app: false,
    form: RegExp(r'^(0|(6[4-9]|[7-9]\d|[1-9]\d{2,5})m|[1-9]\d?g)$'),
    rule: 'such as 512m or 2g, at least 64m, or 0 for no limit',
  ),
  'limits_cpus': (
    title: 'Processor limit',
    app: false,
    form: RegExp(r'^(0|0\.[1-9]\d?|[1-9]\d?(\.\d{1,2})?)$'),
    rule: 'a number of processors such as 1.5, or 0 for no limit',
  ),
  'health_check_enabled': (title: 'Health check', app: true, form: RegExp(r'^(true|false)$'), rule: 'true or false'),
  'health_check_path': (
    title: 'Health check path',
    app: true,
    form: RegExp(r'^/[A-Za-z0-9/_.-]{0,100}$'),
    rule: 'a path such as /health',
  ),
};

Json _tool(String name, String about, Json properties) => {
  'name': name,
  'description': about,
  'eager_input_streaming': true,
  'input_schema': {
    'type': 'object',
    'properties': properties,
    'required': properties.keys.toList(),
    'additionalProperties': false,
  },
};

const _why = {'type': 'string', 'description': 'One plain sentence for the owner that says why this helps.'};

/// Only the tools of what is turned on. Claude doesn't know about the rest.
List<Json> actionTools(Set<AskPower> powers) => [
  if (powers.contains(AskPower.apps))
    _tool(
      'control_resource',
      'Deploys, restarts, starts or stops something, once the owner approves. Deploy is for apps only.',
      {
        'action': {'type': 'string', 'enum': _verbs.keys.toList()},
        'resource_uuid': {'type': 'string', 'description': 'uuid of an app, database or service'},
        'reason': _why,
      },
    ),
  if (powers.contains(AskPower.settings))
    _tool(
      'change_setting',
      'Changes one setting, once the owner approves. It works from the next deployment or restart.',
      {
        'resource_uuid': {
          'type': 'string',
          'description': 'uuid of an app or database. Health checks are for apps only.',
        },
        'setting': {'type': 'string', 'enum': _fields.keys.toList()},
        'value': {
          'type': 'string',
          'description': [for (final f in _fields.entries) '${f.key}: ${f.value.rule}'].join('. '),
        },
        'reason': _why,
      },
    ),
  if (powers.contains(AskPower.look) || powers.contains(AskPower.repair))
    _tool(
      'run_command',
      'Runs one command on a server. Only these forms work, with no pipes or other additions: '
          '${[for (final f in commandForms)
            if (powers.contains(f.changes ? AskPower.repair : AskPower.look)) f.example].join('; ')}. '
          'NAME is the name of a container from container_states.',
      {
        'server_uuid': {'type': 'string', 'description': 'uuid of a server'},
        'command': {'type': 'string'},
        'reason': _why,
      },
    ),
];

bool isAction(String name) => const {'control_resource', 'change_setting', 'run_command'}.contains(name);

class AskActions {
  const AskActions(this._access, this._checks, this.powers);
  final ActionAccess _access;
  final AskChecks _checks;
  final Set<AskPower> powers;

  /// Checks everything and does nothing yet.
  Future<Plan> plan(String name, Object? input) async {
    if (input is! Map || input.values.any((v) => v is! String)) throw const CheckException('That was asked wrongly.');
    final j = Map<String, dynamic>.from(input);
    try {
      return await switch (name) {
        'control_resource' => _control(j),
        'change_setting' => _setting(j),
        'run_command' => _command(j),
        _ => throw const CheckException('There is no such action.'),
      };
    } on ApiException {
      throw const CheckException("Coolify didn't answer, so this couldn't be prepared.");
    }
  }

  void _need(AskPower p) {
    if (!powers.contains(p)) throw CheckException('The owner has not turned on "${p.title}".');
  }

  String _reason(Json j) {
    final r = _checks.redactor.line1(j.str('reason') ?? '').trim();
    return r.length > 300 ? '${r.substring(0, 300)} …' : r;
  }

  /// Coolify's own words stay out of it, and a broken connection is never taken for a no.
  Future<void> _send(Future<Object?> Function() go) async {
    try {
      await go();
    } on ApiException catch (e) {
      throw switch (e.kind) {
        ApiErrorKind.forbidden || ApiErrorKind.unauthenticated => const CheckException(
          'The Coolify token on this phone may not do this. It needs the write and deploy permissions.',
        ),
        ApiErrorKind.offline || ApiErrorKind.timeout || ApiErrorKind.server => const UnsureException(),
        _ => const CheckException('Coolify refused this. Nothing was changed.'),
      };
    }
  }

  Future<Plan> _control(Json j) async {
    _need(AskPower.apps);
    final action = j.str('action'), verb = _verbs[action];
    if (verb == null) throw const CheckException('There is no such action.');
    final r = await _checks.resource(j.str('resource_uuid') ?? '');
    final app = r.kind == ResourceKind.application;
    if (action == 'deploy' && !app) throw const CheckException('Only apps can be deployed.');
    final what = switch (r.kind) {
      ResourceKind.application => 'app',
      ResourceKind.database => 'database',
      ResourceKind.service => 'service',
    };
    return Plan(
      power: AskPower.apps,
      verb: verb,
      target: r.name,
      reason: _reason(j),
      changes: true,
      danger: action == 'stop',
      effect: switch (action) {
        'deploy' => 'Builds the newest code and puts it live.',
        'restart' => 'The $what is away for a moment.',
        'start' => 'Starts the $what.',
        _ => 'The $what is down for everyone until you start it again.',
      },
      run: () async {
        await _send(
          () => _access.post(
            // Coolify calls deploying an app "start".
            '${r.api}/${action == 'deploy' ? 'start' : action}',
            query: action != 'stop' || r.kind == ResourceKind.database ? null : {'docker_cleanup': app ? 'false' : '0'},
          ),
        );
        return 'Coolify accepted it: $verb ${r.name}. It can take a while, so check the status before you say that it worked.';
      },
    );
  }

  Future<Plan> _setting(Json j) async {
    _need(AskPower.settings);
    final key = j.str('setting'), f = _fields[key], value = (j.str('value') ?? '').trim();
    if (f == null) throw const CheckException('That setting can not be changed from here.');
    final r = await _checks.resource(j.str('resource_uuid') ?? '');
    if (r.kind == ResourceKind.service || (f.app && r.kind != ResourceKind.application)) {
      throw const CheckException("This one doesn't have that setting.");
    }
    if (!f.form.hasMatch(value)) throw CheckException("That value isn't allowed. It has to be ${f.rule}.");
    final now = await _checks.settingOf(r, key!);
    return Plan(
      power: AskPower.settings,
      verb: 'Change',
      target: '${f.title.toLowerCase()} of ${r.name}',
      reason: _reason(j),
      changes: true,
      effect: 'It works from the next ${r.kind == ResourceKind.application ? 'deployment' : 'restart'}.',
      value: value,
      before: now == null || now.isEmpty ? 'not set' : now,
      edit: (text) => _setting({...j, 'value': text}),
      run: () async {
        await _send(() => _access.patch(r.api, {key: f.form.pattern.contains('true') ? value == 'true' : value}));
        return 'Saved: ${f.title} of ${r.name} is now $value. It works from the next deployment or restart.';
      },
    );
  }

  Future<Plan> _command(Json j) async {
    final c = readCommand(j.str('command') ?? '');
    _need(c.changes ? AskPower.repair : AskPower.look);
    final uuid = j.str('server_uuid') ?? '', server = await _checks.server(uuid);
    if (c.container case final name?) {
      final owner = await _checks.ownerOf(name);
      // A log can hold what Coolify knows to be secret.
      await _checks.learn(owner);
    }
    return Plan(
      power: c.changes ? AskPower.repair : AskPower.look,
      verb: 'Run',
      target: server,
      reason: _reason(j),
      changes: c.changes,
      effect: c.about,
      command: c.text,
      edit: (text) => _command({...j, 'command': text}),
      run: () async {
        final seconds = c.changes ? 280 : 25;
        final SshResult out;
        try {
          out = await _access.run(uuid, checkedCommand(c.words, seconds: seconds), Duration(seconds: seconds + 10));
        } on SshException catch (e) {
          if (e.kind == SshErrorKind.notSetUp) {
            throw const CheckException("SSH isn't set up for this server on this phone.");
          }
          if (c.changes && e.kind == SshErrorKind.disconnected) throw const UnsureException();
          throw const CheckException("This phone couldn't reach the server over SSH.");
        }
        final left = await _checks.withoutLeftOut([
          ...const LineSplitter().convert(out.stdout),
          ...const LineSplitter().convert(out.stderr),
        ]);
        final s = _checks.keep(
          '${c.text} on $server',
          left.isEmpty ? ['(no output)'] : left,
          route: Routes.server(uuid),
        );
        return '${s.id}: ${s.title}, exit code ${out.exitCode}\n${s.text}';
      },
    );
  }
}
