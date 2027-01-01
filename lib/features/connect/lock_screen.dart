import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/providers.dart';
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

class _LockGateState extends ConsumerState<LockGate> with WidgetsBindingObserver {
  late final AppLifecycleListener _life;
  bool _away = false;
  bool _covered = false;
  bool _canGoBack = false;

  @override
  void initState() {
    super.initState();
    // Registered before the router below it, so it is the first to hear Android's back button.
    WidgetsBinding.instance.addObserver(this);
    // Renews the API client as soon as the connection changes. Without a listener, the next page would
    // renew it while being drawn, which Flutter refuses. It fails while signed out, which is fine.
    ref.listenManual(apiProvider, (_, _) {}, onError: (_, _) {});
    _life = AppLifecycleListener(onInactive: () => setState(() => _away = true), onResume: _back);
  }

  /// Stays covered until it is clear whether the app was away for too long.
  Future<void> _back() async {
    await ref.read(appLockProvider.notifier).settled;
    final now = WidgetsBinding.instance.lifecycleState;
    if (mounted && (now == null || now == AppLifecycleState.resumed)) setState(() => _away = false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _life.dispose();
    super.dispose();
  }

  /// While locked, going back leaves the app. It must not close screens or forms behind the lock.
  @override
  Future<bool> didPopRoute() async {
    if (_covered) await SystemNavigator.pop();
    return _covered;
  }

  /// Android's back gesture reaches every screen at once, so while locked the system keeps it for itself.
  void _cover(bool covered) {
    if (covered == _covered) return;
    _covered = covered;
    WidgetsBinding.instance.addPostFrameCallback((_) => SystemNavigator.setFrameworkHandlesBack(!_covered && _canGoBack));
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final signedIn = session.value?.active != null;
    final locked = signedIn && ref.watch(appLockProvider) == AppLockState.locked;
    final starting = session.isLoading && !session.hasValue;
    final covered = locked || starting || (_away && signedIn);
    _cover(covered);
    return Stack(children: [
      // Kept alive so a half-written form survives, but out of reach of touches and screen readers.
      NotificationListener<NavigationNotification>(
        onNotification: (n) {
          _canGoBack = n.canHandlePop;
          return _covered;
        },
        child: ExcludeSemantics(excluding: covered, child: ExcludeFocus(excluding: covered, child: widget.child)),
      ),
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
