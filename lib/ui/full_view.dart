import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'buttons.dart';

/// True while a log or terminal fills the whole screen, on its side. [AppPage] then shows only its body.
final fullView = ValueNotifier<bool>(false);

void setFullView(bool on) {
  if (fullView.value == on) return;
  fullView.value = on;
  // An empty list gives the choice back to the phone.
  SystemChrome.setPreferredOrientations(
    on ? const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight] : const [],
  );
  SystemChrome.setEnabledSystemUIMode(on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
}

/// Turns the screen on its side and back. Goes back by itself when its page closes.
class FullViewButton extends StatelessWidget {
  const FullViewButton({super.key, this.color});
  final Color? color;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: fullView,
    builder: (context, on, _) => AppIconButton(
      on ? LucideIcons.minimize2 : LucideIcons.maximize2,
      label: on ? 'Back to normal' : 'Full screen, on its side',
      color: color,
      onPressed: () => setFullView(!on),
    ),
  );
}

/// Tells how far two fingers moved apart, as a factor since they came down. Scrolling with one goes on as usual.
class PinchZoom extends StatefulWidget {
  const PinchZoom({super.key, required this.size, required this.onSize, required this.child});
  final double size;
  final ValueChanged<double> onSize;
  final Widget child;

  @override
  State<PinchZoom> createState() => _PinchZoomState();
}

class _PinchZoomState extends State<PinchZoom> {
  final _fingers = <int, Offset>{};
  double? _apart, _from;

  double get _distance => (_fingers.values.first - _fingers.values.last).distance;

  void _lift(PointerEvent e) {
    _fingers.remove(e.pointer);
    _apart = null;
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (e) {
      _fingers[e.pointer] = e.position;
      _apart = _fingers.length == 2 ? _distance : null;
      _from = widget.size;
    },
    onPointerMove: (e) {
      if (!_fingers.containsKey(e.pointer)) return;
      _fingers[e.pointer] = e.position;
      final apart = _apart;
      if (apart == null || apart < 20) return;
      widget.onSize(_from! * _distance / apart);
    },
    onPointerUp: _lift,
    onPointerCancel: _lift,
    child: widget.child,
  );
}
