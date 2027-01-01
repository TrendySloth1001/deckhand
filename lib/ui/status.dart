import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

enum Tone { neutral, success, warning, error, accent }

extension ToneColor on Tone {
  Color of(AppColors c) => switch (this) {
        Tone.neutral => c.fgFaint,
        Tone.success => c.success,
        Tone.warning => c.warning,
        Tone.error => c.error,
        Tone.accent => c.accentText,
      };
}

/// What Coolify's status text means, for example `running:unhealthy` or `exited`.
@immutable
class ResourceStatus {
  const ResourceStatus(this.label, this.tone, {this.changing = false, this.running = false});

  factory ResourceStatus.parse(String? raw) {
    final s = (raw ?? '').toLowerCase().replaceAll('(', ':').replaceAll(')', '').replaceAll(' ', '');
    final state = s.split(':').first;
    final health = s.contains(':') ? s.split(':')[1] : '';
    return switch (state) {
      'running' when health == 'healthy' => const ResourceStatus('Running', Tone.success, running: true),
      'running' when health == 'unhealthy' => const ResourceStatus('Unhealthy', Tone.warning, running: true),
      // No health check is set up, which is normal.
      'running' => const ResourceStatus('Running', Tone.success, running: true),
      'starting' => const ResourceStatus('Starting', Tone.warning, changing: true),
      'restarting' => const ResourceStatus('Restarting', Tone.warning, changing: true),
      'degraded' => const ResourceStatus('Degraded', Tone.warning, running: true),
      'paused' => const ResourceStatus('Paused', Tone.neutral),
      'exited' || 'stopped' || 'created' || 'removing' || 'dead' => const ResourceStatus('Stopped', Tone.error),
      _ => const ResourceStatus('Unknown', Tone.neutral),
    };
  }

  factory ResourceStatus.deployment(String? raw) => switch (raw) {
        'queued' => const ResourceStatus('Queued', Tone.neutral, changing: true),
        'in_progress' => const ResourceStatus('In progress', Tone.accent, changing: true),
        'finished' => const ResourceStatus('Finished', Tone.success),
        'failed' => const ResourceStatus('Failed', Tone.error),
        'cancelled-by-user' || 'cancelled' => const ResourceStatus('Cancelled', Tone.neutral),
        _ => ResourceStatus(raw ?? 'Unknown', Tone.neutral),
      };

  final String label;
  final Tone tone;

  /// Still on its way to another state.
  final bool changing;
  final bool running;
}

/// A coloured dot with plain text, as on the website.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key, this.small = false});
  StatusBadge.text(String label, Tone tone, {super.key, this.small = false}) : status = ResourceStatus(label, tone);

  final ResourceStatus status;
  final bool small;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusDot(status.tone, pulse: status.changing),
          const SizedBox(width: 6),
          Flexible(child: Text(status.label, maxLines: context.largeText ? null : 1, overflow: context.largeText ? null : TextOverflow.ellipsis, style: small ? context.t.caption.copyWith(color: context.c.fgDim) : context.t.dim)),
        ],
      );
}

class StatusDot extends StatefulWidget {
  const StatusDot(this.tone, {super.key, this.pulse = false, this.size = 6});
  final Tone tone;
  final bool pulse;
  final double size;

  @override
  State<StatusDot> createState() => _StatusDotState();
}

class _StatusDotState extends State<StatusDot> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(StatusDot old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.pulse && !MediaQuery.disableAnimationsOf(context)) {
      if (!_a.isAnimating) _a.repeat();
    } else {
      _a.stop();
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.tone.of(context.c), s = widget.size;
    final dot = Container(width: s, height: s, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
    if (!widget.pulse) return dot;
    return SizedBox.square(
      dimension: s,
      child: Stack(clipBehavior: Clip.none, children: [
        AnimatedBuilder(
          animation: _a,
          builder: (_, child) => Opacity(opacity: (1 - _a.value) * 0.6, child: Transform.scale(scale: 1 + _a.value * 1.4, child: child)),
          child: dot,
        ),
        dot,
      ]),
    );
  }
}

/// A small label, such as a build type or a tag.
class AppTag extends StatelessWidget {
  const AppTag(this.label, {super.key, this.tone, this.onRemove});
  final String label;
  final Tone? tone;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final box = BoxDecoration(color: c.control, border: Border.all(color: c.controlBorder), borderRadius: BorderRadius.circular(5));
    final words = [
      if (tone != null) Padding(padding: const EdgeInsets.only(right: 5), child: StatusDot(tone!)),
      Flexible(child: Text(label, maxLines: context.largeText ? null : 1, overflow: context.largeText ? null : TextOverflow.ellipsis, style: context.t.caption.copyWith(color: c.fgDim, fontWeight: FontWeight.w500))),
    ];
    if (onRemove == null) {
      return Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), decoration: box, child: Row(mainAxisSize: MainAxisSize.min, children: words));
    }
    // The tag looks small, but its remove button has a full-size area to hit.
    return Stack(children: [
      Positioned.fill(top: 8, bottom: 8, child: DecoratedBox(decoration: box)),
      Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Row(mainAxisSize: MainAxisSize.min, children: words))),
          AppRemove(onRemove!, label: 'Remove $label'),
        ]),
      ),
    ]);
  }
}

class AppRemove extends StatelessWidget {
  const AppRemove(this.onTap, {super.key, required this.label});
  final VoidCallback onTap;
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: InkResponse(onTap: onTap, radius: 18, child: SizedBox.square(dimension: Gap.touch, child: Icon(Icons.close, size: 13, color: context.c.fgFaint))),
      );
}
