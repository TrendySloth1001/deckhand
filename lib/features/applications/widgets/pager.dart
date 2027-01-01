import 'package:flutter/material.dart';

import '../../../ui/ui.dart';

/// Newer and older pages of a long list. Takes no room when there is only one.
class Pager extends StatelessWidget {
  const Pager({super.key, required this.page, required this.size, required this.total, required this.onPage});

  /// Counted from 0.
  final int page;
  final int size, total;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    if (total <= size && page == 0) return const SizedBox.shrink();
    final last = ((page + 1) * size).clamp(0, total);
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.c.wellBorder)),
      ),
      padding: const EdgeInsets.only(left: 12),
      child: Row(
        children: [
          Expanded(child: Text('${page * size + 1}–$last of $total', style: context.t.caption)),
          AppIconButton(
            LucideIcons.chevronLeft,
            label: 'Previous page',
            onPressed: page == 0 ? null : () => onPage(page - 1),
          ),
          AppIconButton(
            LucideIcons.chevronRight,
            label: 'Next page',
            onPressed: last >= total ? null : () => onPage(page + 1),
          ),
        ],
      ),
    );
  }
}
