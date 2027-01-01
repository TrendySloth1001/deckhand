import 'package:flutter/widgets.dart';

import '../../../ui/ui.dart';

/// A button that opens a list, for sorting and filtering. Shows what is chosen.
class PickButton<T> extends StatelessWidget {
  const PickButton({
    super.key,
    required this.title,
    required this.icon,
    required this.options,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final IconData icon;
  final List<Option<T>> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => AppButton(
    options.where((o) => o.value == value).firstOrNull?.label ?? title,
    icon: icon,
    onPressed: () {
      _pick(context);
      // Without a Future the button doesn't spin while the list is open.
      return null;
    },
  );

  Future<void> _pick(BuildContext context) async {
    final picked = await pickOption<T>(context, title: title, options: options, selected: value);
    if (picked != null) onChanged(picked.value);
  }
}
