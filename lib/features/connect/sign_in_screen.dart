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

  Widget _form() => AppPage(
        title: widget.adding ? 'Add a Coolify' : 'Deckhand',
        narrow: true,
        children: [
          Text('Connect to your Coolify', style: context.t.page),
          Text('Deckhand talks straight to your own server. Your token stays on this phone.', style: context.t.dim),
          if (_problem != null) Callout(_problem!, tone: Tone.error),
          AppSection(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AppTextField(label: 'Address', controller: _address, hint: 'https://coolify.example.com', keyboard: TextInputType.url, error: _addressError, action: TextInputAction.next),
              const SizedBox(height: 14),
              AppTextField(label: 'API token', controller: _token, hint: '1|…', secret: true, error: _tokenError, action: TextInputAction.next),
              const SizedBox(height: 14),
              AppTextField(label: 'Name (optional)', controller: _name, hint: 'Production', action: TextInputAction.done),
              const SizedBox(height: 12),
              AppButton('Connect', kind: ButtonKind.primary, expand: true, onPressed: _connect),
            ]),
          ),
          AppSection(
            title: 'Where to get a token',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('In Coolify, open Keys & Tokens, then API Tokens, and create one with:', style: context.t.dim),
              const SizedBox(height: 8),
              for (final (name, why) in const [
                ('read', 'see everything'),
                ('write', 'change settings'),
                ('deploy', 'deploy, start and stop'),
                ('read:sensitive', 'see logs and secret values'),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text.rich(TextSpan(children: [TextSpan(text: name, style: context.t.code), TextSpan(text: '  $why', style: context.t.caption)])),
                ),
              const SizedBox(height: 4),
              Text('Leave out root. A token with fewer permissions does less harm if the phone is lost.', style: context.t.caption),
              const SizedBox(height: 8),
              AppButton('Open API tokens', icon: LucideIcons.externalLink, onPressed: _openTokens),
            ]),
          ),
          const OldKeysSection(),
        ],
      );
}
