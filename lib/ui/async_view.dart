import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api/api_client.dart';
import '../core/ssh/ssh.dart';
import '../core/theme/app_colors.dart';
import 'buttons.dart';
import 'callout.dart';
import 'status.dart';

/// The error itself, when it came through another provider.
Object unwrapError(Object error) => error is ProviderException ? unwrapError(error.exception) : error;

/// Words for any error that are safe to show.
String errorText(Object error) {
  final e = unwrapError(error);
  return switch (e) {
    ApiException(:final message) => message,
    SshException(:final message) => message,
    FormatException(:final message) => message,
    _ => 'Something went wrong.',
  };
}

/// Shows a provider's loading, error, empty and loaded states the same way everywhere.
/// While it reloads, or if a reload fails, the last data stays on screen.
class AsyncView<T> extends StatefulWidget {
  const AsyncView({super.key, required this.value, required this.data, required this.onRetry, this.loading, this.isEmpty, this.empty});

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final VoidCallback onRetry;

  /// Defaults to [SkeletonList].
  final Widget? loading;
  final bool Function(T data)? isEmpty;
  final Widget? empty;

  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> {
  /// Keeps the content alive while the warning above it comes and goes. Without it every failed
  /// reload would build the content anew, and a form opened from it could no longer save.
  final _content = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final AsyncView(:value, :data, :onRetry, :isEmpty, :empty) = widget;
    if (value.hasValue) {
      final d = value.requireValue;
      final body = KeyedSubtree(key: _content, child: (isEmpty?.call(d) ?? false) && empty != null ? empty : data(d));
      if (!value.hasError) return body;
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Callout('${errorText(value.error!)} Showing what was loaded before.', tone: Tone.warning, action: AppButton('Try again', onPressed: onRetry)),
        const SizedBox(height: 12),
        body,
      ]);
    }
    if (value.hasError) return ErrorState(value.error!, onRetry: onRetry);
    return widget.loading ?? const SkeletonList();
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState(this.error, {super.key, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final e = unwrapError(error);
    final (icon, title) = switch (e) {
      ApiException(kind: ApiErrorKind.offline || ApiErrorKind.timeout) => (LucideIcons.wifiOff, 'No connection'),
      ApiException(kind: ApiErrorKind.forbidden) => (LucideIcons.lock, 'Not allowed'),
      ApiException(kind: ApiErrorKind.unauthenticated) => (LucideIcons.keyRound, 'Sign in again'),
      ApiException(kind: ApiErrorKind.notFound) => (LucideIcons.searchX, 'Not found'),
      _ => (LucideIcons.circleAlert, "Couldn't load this"),
    };
    return EmptyState(icon: icon, title: title, text: errorText(error), action: AppButton('Try again', icon: LucideIcons.refreshCw, onPressed: onRetry));
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.text, this.action});
  final IconData icon;
  final String title;
  final String? text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 26, color: context.c.fgFaint),
            const SizedBox(height: 10),
            Text(title, textAlign: TextAlign.center, style: context.t.title),
            if (text != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(text!, textAlign: TextAlign.center, style: context.t.dim)),
            if (action != null) Padding(padding: const EdgeInsets.only(top: 14), child: action!),
          ]),
        ),
      );
}

/// A grey block that gently fades while something loads.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width, this.height = 12, this.radius = 5});
  final double? width;
  final double height;
  final double radius;
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _a.stop();
    } else if (!_a.isAnimating) {
      _a.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.45, end: 1.0).animate(_a),
        child: Container(width: widget.width, height: widget.height, decoration: BoxDecoration(color: context.c.selected, borderRadius: BorderRadius.circular(widget.radius))),
      );
}

class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.rows = 5});
  final int rows;
  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Loading',
        child: Container(
          decoration: BoxDecoration(color: context.c.card, border: Border.all(color: context.c.cardBorder), borderRadius: BorderRadius.circular(Gap.radiusCard)),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < rows; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: Row(children: [
                  const Skeleton(width: 30, height: 30, radius: 8),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      FractionallySizedBox(widthFactor: 0.45 + (i % 3) * 0.12, child: const Skeleton()),
                      const SizedBox(height: 7),
                      FractionallySizedBox(widthFactor: 0.3 + (i % 2) * 0.1, child: const Skeleton(height: 9)),
                    ]),
                  ),
                ]),
              ),
          ]),
        ),
      );
}
