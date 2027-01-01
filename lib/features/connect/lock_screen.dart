import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/app_lock.dart';
import '../../core/auth/session.dart';
import '../../ui/ui.dart';

/// Covers the whole app, sheets included, while it is locked or in the app switcher.
class LockGate extends ConsumerStatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<LockGate> createState() => _LockGateState();
}

class _LockGateState extends ConsumerState<LockGate> {
  late final AppLifecycleListener _life;
  bool _away = false;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onInactive: () => setState(() => _away = true), onResume: () => setState(() => _away = false));
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final signedIn = session.value?.active != null;
    final locked = signedIn && ref.watch(appLockProvider) == AppLockState.locked;
    final starting = session.isLoading && !session.hasValue;
    final covered = locked || starting || (_away && signedIn);
    return Stack(children: [
      // Kept alive so a half-written form survives, but out of reach of touches and screen readers.
      ExcludeSemantics(excluding: covered, child: ExcludeFocus(excluding: covered, child: widget.child)),
      if (covered) Positioned.fill(child: Material(color: context.c.app, child: locked ? const _Unlock() : const SizedBox.shrink())),
    ]);
  }
}

class _Unlock extends ConsumerStatefulWidget {
  const _Unlock();
  @override
  ConsumerState<_Unlock> createState() => _UnlockState();
}

class _UnlockState extends ConsumerState<_Unlock> {
  bool? _available;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _try());
  }

  Future<void> _try() async {
    final ok = await ref.read(deviceAuthProvider).available();
    if (!mounted) return;
    setState(() => _available = ok);
    if (ok) await ref.read(appLockProvider.notifier).unlock();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: EmptyState(
          icon: LucideIcons.lock,
          title: 'Deckhand is locked',
          text: _available == false
              ? 'This phone has no screen lock. Set up a PIN, fingerprint or face unlock in its settings, then try again. Deckhand can control your servers, so it always needs one.'
              : 'Unlock with your fingerprint, face or phone PIN.',
          action: AppButton(_available == false ? 'Try again' : 'Unlock', kind: ButtonKind.primary, onPressed: _try),
        ),
      );
}
