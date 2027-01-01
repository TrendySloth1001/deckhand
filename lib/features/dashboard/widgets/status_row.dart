import 'package:flutter/material.dart';

import '../../../ui/ui.dart';

/// A row with a status at its end. With large text on a narrow screen the status goes under
/// the text instead, because next to it the name would have no room.
class StatusRow extends StatelessWidget {
  const StatusRow({
    super.key,
    required this.title,
    this.leading,
    this.subtitle,
    this.status,
    this.action,
    required this.onTap,
  });
  final String title;
  final Widget? leading, subtitle, status;

  /// A small button that stays at the end.
  final Widget? action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final below = MediaQuery.textScalerOf(context).scale(10) > 13 && !Breaks.isWide(context);
    final beside = [if (status != null && !below) Flexible(child: status!), ?action];
    return AppRow(
      title: title,
      leading: leading,
      subtitle: below && status != null
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [?subtitle, status!])
          : subtitle,
      trailing: beside.isEmpty ? null : Row(mainAxisSize: MainAxisSize.min, children: beside),
      chevron: action == null,
      onTap: onTap,
    );
  }
}
