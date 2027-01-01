import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/overview.dart';
import '../data/search.dart';
import '../widgets/status_row.dart';

/// More than this in one group is easier to narrow down by typing than to scroll through.
const _perGroup = 12;

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  String _query = '';

  void _retry() {
    ref.invalidate(allProjectsProvider);
    ref.invalidate(homeServersProvider);
    ref.invalidate(resourcesJsonProvider);
    ref.invalidate(allTagsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(searchIndexProvider);
    final asked = _query.trim().isNotEmpty;
    final groups = asked ? index.find(_query) : [index.groups.last];
    return AppPage(
      title: 'Search',
      narrow: true,
      children: [
        SearchField(hint: 'Name, domain or page', autofocus: true, onChanged: (v) => setState(() => _query = v)),
        if (index.error != null)
          Callout(
            '${errorText(index.error!)} Some results may be missing.',
            tone: Tone.warning,
            action: AppButton('Try again', onPressed: _retry),
          ),
        for (final g in groups)
          AppSection(
            key: ValueKey(g.title),
            title: g.title,
            padded: false,
            child: AppRows(
              children: [
                for (final h in g.hits.take(asked ? _perGroup : g.hits.length)) _row(h),
                if (asked && g.hits.length > _perGroup)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      '${count(g.hits.length - _perGroup, 'more result')}. Type more to narrow it down.',
                      style: context.t.caption,
                    ),
                  ),
              ],
            ),
          ),
        if (asked && index.loading)
          const SkeletonList(rows: 2)
        else if (groups.isEmpty)
          EmptyState(
            icon: LucideIcons.searchX,
            title: 'Nothing found for "${_query.trim()}"',
            text: 'Check the spelling, or try part of the name.',
          ),
      ],
    );
  }

  Widget _row(SearchHit h) => StatusRow(
    title: h.title,
    leading: RowIcon(h.icon),
    subtitle: h.subtitle == null || h.subtitle!.isEmpty
        ? null
        : Text(h.subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis),
    status: h.status == null ? null : StatusBadge(h.status!, small: true),
    onTap: () => isMainTab(h.route) ? context.go(h.route) : context.push(h.route),
  );
}
