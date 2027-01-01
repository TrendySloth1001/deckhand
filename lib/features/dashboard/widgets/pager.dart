import 'package:flutter/material.dart';

import '../../../ui/ui.dart';

/// "1–25 of 72" with buttons for the pages before and after.
class Pager extends StatelessWidget {
  const Pager({
    super.key,
    required this.from,
    required this.to,
    required this.total,
    required this.page,
    required this.lastPage,
    required this.onPage,
  });
  final int from, to, total, page, lastPage;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text('$from–$to of $total', style: context.t.caption)),
      if (lastPage > 1) ...[
        AppIconButton(
          LucideIcons.chevronLeft,
          label: 'Previous page',
          onPressed: page > 1 ? () => onPage(page - 1) : null,
        ),
        AppIconButton(
          LucideIcons.chevronRight,
          label: 'Next page',
          onPressed: page < lastPage ? () => onPage(page + 1) : null,
        ),
      ],
    ],
  );
}

/// Filters side by side, or under each other when the text is large.
class FilterBar extends StatelessWidget {
  const FilterBar({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      AppGrid(minWidth: MediaQuery.textScalerOf(context).scale(140), gap: 8, children: children);
}
