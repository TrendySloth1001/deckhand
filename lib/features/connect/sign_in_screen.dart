import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/auth/app_lock.dart';
import '../../core/auth/session.dart';
import '../../core/router.dart';
import '../../core/ssh/old_keys_section.dart';
import '../../ui/ui.dart';

/// Connects to a Coolify with its address and an API token.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key, this.adding = false});
  final bool adding;
  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _address = TextEditingController(), _token = TextEditingController(), _name = TextEditingController();
  String? _addressError, _tokenError, _problem;

  @override
  void dispose() {
    _address.dispose();
    _token.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _problem = null;
      _addressError = null;
      _tokenError = _token.text.trim().isEmpty ? 'Paste your API token.' : null;
    });
    try {
      normaliseAddress(_address.text);
    } on FormatException catch (e) {
      setState(() => _addressError = e.message);
    }
    if (_addressError != null || _tokenError != null) return;
    final auth = ref.read(deviceAuthProvider);
    if (!await auth.available()) {
      if (mounted) setState(() => _problem = 'Set up a screen lock on this phone first. Deckhand can control your servers, so it always opens locked.');
      return;
    }
    // Proves who is holding the phone before a token is kept on it, and opens the app once signed in.
    if (!await ref.read(appLockProvider.notifier).unlock()) return;
    try {
      await ref.read(sessionProvider.notifier).signIn(address: _address.text, token: _token.text, name: _name.text);
      await Clipboard.setData(const ClipboardData(text: ''));
      if (mounted && widget.adding) context.go(Routes.home);
    } catch (e) {
      if (mounted) setState(() => _problem = errorText(e));
    }
  }

  Future<void> _openTokens() async {
    final String base;
    try {
      base = normaliseAddress(_address.text);
    } on FormatException catch (e) {
      setState(() => _addressError = e.message);
      return;
    }
    await launchUrl(Uri.parse('$base/security/api-tokens'), mode: LaunchMode.externalApplication);
  }

  Future<void> _startAgain() async {
    final sure = await confirmAction(
      context,
      title: 'Remove the saved connections?',
      text: "Every token and SSH key on this phone is removed, and you sign in again with a new token. "
          "Do this only if trying again and restarting the phone don't help.",
      button: 'Remove',
      danger: true,
    );
    if (sure != null && mounted) await runAction(context, ref.read(sessionProvider.notifier).startAgain);
  }

  /// The connections may still be there, so this must not look as if nobody ever signed in.
  Widget _unreadable() => AppPage(
        title: 'Deckhand',
        narrow: true,
        children: [
          EmptyState(
            icon: LucideIcons.circleAlert,
            title: 'Could not read the saved connections',
            text: "The phone's secure storage didn't answer. Nothing was removed.",
            action: Wrap(spacing: Gap.s, runSpacing: Gap.s, alignment: WrapAlignment.center, children: [
              AppButton('Try again', icon: LucideIcons.refreshCw, kind: ButtonKind.primary, onPressed: () => ref.invalidate(sessionProvider)),
              AppButton('Start again', onPressed: _startAgain),
            ]),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) => ref.watch(sessionProvider.select((s) => s.hasError && !s.hasValue)) ? _unreadable() : _form();

  List<Widget> get _fields => [
        if (_problem != null) ...[Callout(_problem!, tone: Tone.error), const SizedBox(height: 16)],
        AppTextField(
          label: 'Address',
          controller: _address,
          hint: 'https://coolify.example.com',
          leading: LucideIcons.globe,
          keyboard: TextInputType.url,
          error: _addressError,
          action: TextInputAction.next,
        ),
        const SizedBox(height: 16),
        AppTextField(
          label: 'API token',
          controller: _token,
          hint: '1|…',
          leading: LucideIcons.keyRound,
          secret: true,
          error: _tokenError,
          action: widget.adding ? TextInputAction.next : TextInputAction.done,
        ),
        if (widget.adding) ...[
          const SizedBox(height: 16),
          AppTextField(label: 'Name (optional)', controller: _name, hint: 'Production', leading: LucideIcons.tag, action: TextInputAction.done),
        ],
        const SizedBox(height: 20),
        AppButton('Connect', icon: LucideIcons.plug, kind: ButtonKind.primary, expand: true, onPressed: _connect),
        const SizedBox(height: 10),
        AppButton('How to get a token', icon: LucideIcons.circleQuestionMark, expand: true, onPressed: _showHelp),
      ];

  Widget _form() => widget.adding
      ? AppPage(
          title: 'Add a Coolify',
          narrow: true,
          children: [AppSection(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _fields))],
        )
      : _welcome();

  Widget _welcome() {
    final c = context.c;
    return Scaffold(
      backgroundColor: c.app,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - 48)),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Align(alignment: Alignment.centerLeft, child: BrandMark()),
                      const SizedBox(height: 24),
                      Semantics(
                        header: true,
                        child: Text('Welcome to Deckhand', style: context.t.page.copyWith(fontSize: 28, height: 1.2, letterSpacing: -0.8)),
                      ),
                      const SizedBox(height: 8),
                      Text('Connect your Coolify to see and control your apps from this phone.', style: context.t.dim.copyWith(fontSize: 15, height: 1.45)),
                      const SizedBox(height: 32),
                      ..._fields,
                      const SizedBox(height: 24),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(padding: const EdgeInsets.only(top: 1), child: Icon(LucideIcons.shieldCheck, size: 15, color: c.fgFaint)),
                          const SizedBox(width: 8),
                          Expanded(child: Text('Your token stays on this phone. Deckhand talks straight to your own server.', style: context.t.caption)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const OldKeysSection(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showHelp() async {
    final open = await showAppSheet<bool>(context, builder: (_) => const _TokenHelp());
    if (open == true && mounted) await _openTokens();
  }
}

/// Where to make a token, and what each permission is for.
class _TokenHelp extends StatelessWidget {
  const _TokenHelp();

  @override
  Widget build(BuildContext context) => SheetBody(
        title: 'How to get a token',
        buttons: [
          AppButton('Open API tokens', icon: LucideIcons.externalLink, kind: ButtonKind.primary, onPressed: () => Navigator.pop(context, true)),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (icon, step) in const [
              (LucideIcons.globe, 'In Coolify, open Keys & Tokens, then API Tokens.'),
              (LucideIcons.keyRound, 'Create a token with the permissions you need.'),
              (LucideIcons.clipboardPaste, 'Copy it, and paste it here.'),
            ])
              _Step(icon, step),
            const SizedBox(height: 8),
            AppRows(
              children: [
                for (final (icon, name, why) in const [
                  (LucideIcons.eye, 'read', 'See everything'),
                  (LucideIcons.pencil, 'write', 'Change settings'),
                  (LucideIcons.rocket, 'deploy', 'Deploy and stop'),
                  (LucideIcons.scrollText, 'read:sensitive', 'See logs and secrets'),
                ])
                  FactRow(icon, name, why),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(padding: const EdgeInsets.only(top: 1), child: Icon(LucideIcons.triangleAlert, size: 15, color: context.c.fgFaint)),
                const SizedBox(width: 8),
                Expanded(child: Text('Leave out root. A token with fewer permissions does less harm if the phone is lost.', style: context.t.caption)),
              ],
            ),
          ],
        ),
      );
}

class _Step extends StatelessWidget {
  const _Step(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: context.c.accentTint, borderRadius: BorderRadius.circular(9)),
              child: Icon(icon, size: 16, color: context.c.accentText),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: context.t.body)),
          ],
        ),
      );
}
