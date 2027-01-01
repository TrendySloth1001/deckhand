import 'package:flutter/widgets.dart';

import '../../../ui/ui.dart';

/// Newer and older, under a list that comes in pages. Takes no room when there is one page.
class RunsPager extends StatelessWidget {
  const RunsPager({super.key, required this.page, required this.pages, required this.onPage});
  final int page, pages;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) => pages < 2
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.m, vertical: Gap.xs),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Gap.s,
            children: [
              AppButton('Newer', onPressed: page > 1 ? () => onPage(page - 1) : null),
              Text('Page $page of $pages', style: context.t.caption),
              AppButton('Older', onPressed: page < pages ? () => onPage(page + 1) : null),
            ],
          ),
        );
}
