import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/ui.dart';
import '../data/restores.dart';

/// Follows a restore. It goes on without this sheet, and can be opened again.
Future<void> showRestoreProgress(BuildContext context, String database, int id) => showAppSheet<void>(
  context,
  builder: (_) => Consumer(
    builder: (context, ref, _) {
      final key = (database, id);
      return SheetBody(
        title: 'Restore',
        subtitle: 'You can close this. The restore goes on.',
        child: AsyncView(
          value: ref.watch(restoreStatusProvider(key)),
          onRetry: () => ref.invalidate(restoreStatusProvider(key)),
          loading: const SkeletonList(rows: 2),
          data: (r) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StatusBadge(r.status),
              const SizedBox(height: Gap.m),
              if (r.json['output'] == null)
                Text(
                  "Your token can't read the output. That needs the read:sensitive permission.",
                  style: context.t.dim,
                )
              else
                ClipRRect(
                  borderRadius: BorderRadius.circular(Gap.radiusCard),
                  child: SizedBox(
                    height: 260,
                    child: LogView(
                      lines: [
                        for (final l in (r.output ?? '').trimRight().split('\n'))
                          if (l.isNotEmpty) LogLine(l),
                      ],
                      emptyText: 'No output yet.',
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  ),
);
