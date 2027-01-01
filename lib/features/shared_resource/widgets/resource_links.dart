import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../ui/ui.dart';
import '../data/resource_names.dart';
import '../resource_ref.dart';

/// A section with all applications, databases or services, each opening [page].
class ResourceLinks extends ConsumerWidget {
  const ResourceLinks(this.kind, {super.key, required this.page});
  final ResourceKind kind;
  final String Function(ResourceRef resource) page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = '${kind.path[0].toUpperCase()}${kind.path.substring(1)}';
    final provider = resourceNamesProvider(kind);
    return AppSection(
      title: title,
      padded: false,
      child: AsyncView(
        value: ref.watch(provider),
        loading: const SkeletonList(rows: 3),
        onRetry: () => ref.invalidate(provider),
        isEmpty: (r) => r.isEmpty,
        empty: EmptyState(icon: LucideIcons.box, title: 'No ${kind.path}'),
        data: (all) => AppRows(
          children: [for (final r in all) AppRow(title: r.name, onTap: () => context.push(page(r)))],
        ),
      ),
    );
  }
}
