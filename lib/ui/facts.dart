import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_colors.dart';
import 'code_view.dart';

/// One fact on one line: an icon, what it is, and the value at the end. Long values go under the name.
/// For things to read. Settings that can be edited are [DetailRow]s.
class FactRow extends StatelessWidget {
  const FactRow(this.icon, this.label, this.value, {super.key, this.onTap, this.copyable = false});
  final IconData icon;
  final String label, value;
  final VoidCallback? onTap;

  /// A tap anywhere copies it.
  final bool copyable;

  @override
  Widget build(BuildContext context) {
    final c = context.c, t = context.t;
    // Larger letters leave room for fewer of them.
    final size = MediaQuery.textScalerOf(context).scale(14) / 14;
    final stacked = context.largeText || (label.length + value.length) * size > 38;
    final name = Text(label, style: t.dim);
    final text = Text(
      value,
      textAlign: stacked ? TextAlign.start : TextAlign.end,
      style: copyable ? t.code.copyWith(fontSize: 13) : t.body.copyWith(fontWeight: FontWeight.w500),
    );
    final tap = copyable ? () => copyText(context, value, what: '$label copied') : onTap;
    return Semantics(
      container: true,
      button: tap == null ? null : true,
      onTapHint: copyable ? 'copy' : null,
      child: InkWell(
        onTap: tap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: context.look.height(48)),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: context.look.space(10)),
            child: Row(
              children: [
                Icon(icon, size: 17, color: c.fgFaint),
                const SizedBox(width: 11),
                if (stacked)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [name, const SizedBox(height: 2), text],
                    ),
                  )
                else ...[
                  // A long name wraps, and the value keeps its place at the edge.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.4),
                    child: name,
                  ),
                  const SizedBox(width: 16),
                  Expanded(child: text),
                ],
                if (tap != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 7),
                    child: Icon(copyable ? LucideIcons.copy : LucideIcons.chevronRight, size: 15, color: c.fgFaint),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
