import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/app_lock.dart';
import '../../../core/auth/session.dart';
import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../core/ssh/old_keys_section.dart';
import '../../../core/ssh/ssh.dart';
import '../../../core/ssh/ssh_commands.dart';
import '../../../core/ssh/ssh_login.dart';
import '../../../core/ssh/ssh_pool.dart';
import '../../../core/ssh/ssh_setup.dart';
import '../../../ui/ui.dart';
import '../data/servers.dart';
import '../widgets/host_key_sheet.dart';
import '../widgets/phone_key_section.dart';

/// Explains SSH, sets it up for one server, and removes it again.
class SetupScreen extends ConsumerWidget {
  const SetupScreen(this.serverUuid, {super.key, this.onOpen});
  final String serverUuid;

  /// What "Open terminal" does when this stands in for a terminal. Otherwise it goes to one.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final server = ref.watch(terminalServerProvider(serverUuid));
    final setup = ref.watch(sshSetupProvider(serverUuid));
    final suggestion = ref.watch(suggestedTargetProvider(serverUuid));
    final s = server.value, target = setup.value?.target ?? suggestion.value;
    if (s == null || target == null || !setup.hasValue) {
      return AppPage(
        title: 'SSH',
        children: [
          AsyncView(
            value: setup.hasError ? setup.whenData((_) => null) : server.whenData((_) => null),
            onRetry: () => ref
              ..invalidate(sshSetupProvider(serverUuid))
              ..invalidate(terminalServersProvider),
            data: (_) => const SkeletonList(),
          ),
        ],
      );
    }
    return _Setup(server: s, setup: setup.value, target: target, onOpen: onOpen);
  }
}

class _Setup extends ConsumerStatefulWidget {
  const _Setup({required this.server, required this.setup, required this.target, this.onOpen});
  final TerminalServer server;
  final SshSetup? setup;
  final SshTarget target;
  final VoidCallback? onOpen;

  @override
  ConsumerState<_Setup> createState() => _SetupState();
}

class _SetupState extends ConsumerState<_Setup> {
  Object? _problem;
  String get _uuid => widget.server.uuid;
  SshSetupController get _setup => ref.read(sshSetupProvider(_uuid).notifier);

  /// Runs a step and keeps what went wrong on the page, because the text says what to do next.
  /// A step that was called off gives null, and leaves an earlier problem where it is.
  Future<void> _try(Future<String?> Function() step) async {
    Object? problem;
    String? done;
    try {
      done = await step();
      if (done == null) return;
    } catch (e) {
      problem = e;
    }
    if (!mounted) return;
    setState(() => _problem = problem);
    if (done != null) toast(context, done, tone: Tone.success);
  }

  Future<void> _save(Map<String, Object?> v) {
    final t = widget.target;
    return _setup.saveTarget(
      host: '${v['host'] ?? t.host}',
      port: (v['port'] as num?)?.toInt() ?? t.port,
      user: '${v['user'] ?? t.user}',
    );
  }

  Future<void> _connect([String? password]) => _try(() async {
    if (widget.target.host.isEmpty && password == null) {
      throw const SshException(
        SshErrorKind.unreachable,
        "Enter the server's own IP address first. Tap Edit next to Address.",
      );
    }
    if (widget.setup == null && password == null) await _save(const {});
    final setup = await ref.read(sshSetupProvider(_uuid).future);
    if (setup?.hostKey == null) {
      final seen = await _setup.readHostKey();
      if (!mounted || !await confirmHostKey(context, widget.server, seen)) return null;
      await _setup.trust(seen);
    }
    if (password != null) await ref.read(sshLoginProvider(_uuid)).allowKey(password);
    // A connection that is still open would hide a problem with making a new one.
    ref.read(sshConnectionProvider(_uuid)).reset();
    await ref.read(sshLoginProvider(_uuid)).check();
    return 'SSH works';
  });

  /// The short way: the address and the password in one form, and the phone's key is added to the server.
  Future<void> _withPassword() async {
    final t = widget.target;
    String? password;
    final ok = await showFormSheet(
      context,
      title: 'Set up with a password',
      subtitle: "Used once to add this phone's key to the server. It isn't saved.",
      fields: [
        ..._fields,
        const FieldSpec(
          'password',
          'Password',
          kind: FieldKind.secret,
          required: true,
          help: 'Of this user on the server, not of Coolify.',
        ),
      ],
      initial: {'host': t.host, 'port': t.port, 'user': t.user},
      changesOnly: false,
      saveLabel: 'Continue',
      onSave: (v) async {
        await _save(v);
        password = '${v['password']}';
      },
    );
    if (ok && password != null && mounted) await _connect(password);
  }

  Future<void> _reviewKey() => _try(() async {
    final old = widget.setup!.hostKey!;
    final seen = await _setup.readHostKey();
    if (seen == old) return 'The key is still the same';
    if (!mounted || !await confirmHostKey(context, widget.server, seen, old: old)) return null;
    if (!await ref.read(appLockProvider.notifier).confirm('Trust the new key of ${widget.server.name}')) return null;
    await _setup.trust(seen);
    await ref.read(sshLoginProvider(_uuid)).check();
    return 'The new key is trusted';
  });

  Future<void> _remove() async {
    final chosen = await confirmAction(
      context,
      title: 'Remove SSH for ${widget.server.name}?',
      text: 'Terminals and live usage for this server stop working on this phone.',
      button: 'Remove',
      danger: true,
      options: [
        const ConfirmOption(
          'key',
          'Also take the key off the server',
          initial: true,
          help: 'Needs a working connection. Turn it off if the server is gone.',
        ),
      ],
    );
    if (chosen == null) return;
    await _try(() async {
      if (chosen.contains('key')) await ref.read(sshLoginProvider(_uuid)).removeKeyFromServer();
      await _setup.forget();
      return 'SSH removed';
    });
  }

  /// Coolify's own name often leads to Cloudflare or another proxy, which carries web pages but not SSH.
  bool get _throughProxy => switch (_problem) {
    SshException(kind: SshErrorKind.unreachable) => widget.target.host == ref.read(sessionProvider).value?.active?.host,
    _ => false,
  };

  void _open() => widget.onOpen == null ? context.push(Routes.shell(_uuid)) : widget.onOpen!();

  @override
  Widget build(BuildContext context) {
    final setup = widget.setup, t = widget.target, ready = setup?.ready ?? false;
    final changed = switch (_problem) {
      SshException(kind: SshErrorKind.hostKeyChanged) => true,
      _ => false,
    };
    return AppPage(
      title: 'SSH',
      subtitle: Text(widget.server.name),
      narrow: true,
      bottomBar: ready
          ? ActionBar(
              buttons: [
                AppButton('Test', icon: LucideIcons.refreshCw, onPressed: _connect),
                if (widget.server.terminalOn)
                  AppButton('Open terminal', icon: LucideIcons.terminal, kind: ButtonKind.primary, onPressed: _open),
              ],
            )
          : ActionBar(
              buttons: [
                AppButton('Connect', onPressed: _connect),
                AppButton(
                  'Use a password',
                  icon: LucideIcons.keyRound,
                  kind: ButtonKind.primary,
                  onPressed: _withPassword,
                ),
              ],
            ),
      children: [
        if (_problem != null)
          Callout(
            errorText(_problem!),
            tone: Tone.error,
            action: changed ? AppButton('Review the new key', onPressed: _reviewKey) : null,
          ),
        if (_throughProxy)
          const Callout(
            'This is the web address of your Coolify. If it goes through Cloudflare or another proxy, SSH can\'t use it. '
            "Tap Edit below and enter the server's own IP address.",
            tone: Tone.warning,
          ),
        if (!ready) _explain(context),
        EditableSection(
          title: 'Address',
          fields: _fields,
          values: {'host': t.host, 'port': t.port, 'user': t.user},
          onSave: _save,
        ),
        if (setup == null && widget.server.onlyInsideCoolify)
          Callout(
            "Enter the server's own IP address above. Coolify reaches this server as ${widget.server.ip}, which only works "
            "from inside Coolify, and Coolify's web address often goes through Cloudflare, which doesn't carry SSH.",
          ),
        PhoneKeySection(user: t.user),
        const OldKeysSection(),
        if (setup?.hostKey case final key?)
          AppSection(
            title: 'Server key',
            subtitle: 'Deckhand only connects while the server shows this key.',
            padded: false,
            actions: [AppButton('Check', onPressed: _reviewKey)],
            child: AppRows(
              children: [
                DetailRow('${key.label} fingerprint', key.fingerprint, copyable: true),
                DetailRow('Trusted since', dateTime(setup!.trustedAt)),
              ],
            ),
          ),
        if (setup != null) ...[
          RemoveByHandSection(user: t.user),
          DangerZone(
            title: 'Remove SSH',
            text: 'Forgets this server on this phone, and can take the key off the server too.',
            action: AppButton('Remove', icon: LucideIcons.trash2, kind: ButtonKind.danger, onPressed: _remove),
          ),
        ],
      ],
    );
  }

  Widget _explain(BuildContext context) => AppSection(
    title: 'How it works',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, line) in const [
          "Coolify's own terminal doesn't accept apps, so this phone connects to the server itself, over SSH. "
              'It is used for terminals and for live usage.',
          "Tap Use a password, and enter the server's address, user and password.",
          "Compare the server's fingerprint. The phone's key is then added, and the password is forgotten.",
          'Or without a password: run the command below on the server, and tap Connect.',
        ].indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
            child: Text(i == 0 ? line : '$i. $line', style: context.t.dim),
          ),
      ],
    ),
  );

  static final _fields = [
    FieldSpec(
      'host',
      'Host',
      required: true,
      help: 'A name or an IP address that this phone can reach.',
      validate: (v) => isHost('${v ?? ''}') ? null : 'Enter only a host name or an IP address.',
    ),
    FieldSpec(
      'port',
      'Port',
      kind: FieldKind.number,
      required: true,
      validate: (v) => v is int && v > 0 && v < 65536 ? null : 'Enter a number from 1 to 65535.',
    ),
    FieldSpec(
      'user',
      'User',
      required: true,
      help: 'Someone other than root needs permission to run docker.',
      validate: (v) => isUserName('${v ?? ''}') ? null : 'Enter the name of a user on the server.',
    ),
  ];
}
