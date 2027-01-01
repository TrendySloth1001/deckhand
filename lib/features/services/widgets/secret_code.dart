import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/app_lock.dart';
import '../../../ui/ui.dart';

/// A file that can hold passwords: hidden until the phone's owner asks to see it.
class SecretCode extends ConsumerStatefulWidget {
  const SecretCode(this.code, {super.key, required this.name});
  final String code;

  /// Used in sentences, for example "compose file".
  final String name;

  @override
  ConsumerState<SecretCode> createState() => _SecretCodeState();
}

class _SecretCodeState extends ConsumerState<SecretCode> {
  bool _shown = false;

  Future<void> _show() async {
    if (await ref.read(appLockProvider.notifier).confirm('Show the ${widget.name}') && mounted) {
      setState(() => _shown = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Hidden, because the ${widget.name} can contain passwords.', style: context.t.dim),
          const SizedBox(height: Gap.s),
          AppButton('Show', icon: LucideIcons.eye, onPressed: _show),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CodeView(widget.code, maxHeight: MediaQuery.sizeOf(context).height * 0.6, secret: true),
        const SizedBox(height: Gap.s),
        AppButton('Hide', icon: LucideIcons.eyeOff, onPressed: () => setState(() => _shown = false)),
      ],
    );
  }
}
