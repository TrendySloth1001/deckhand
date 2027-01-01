import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/dns.dart';
import '../data/resource_names.dart';
import '../paths.dart';
import '../resource_ref.dart';
import '../widgets/resource_links.dart';

/// The DNS zones Coolify can change, and the resources whose records it can make.
class DnsScreen extends ConsumerWidget {
  const DnsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    title: 'DNS',
    onRefresh: () {
      ref.invalidate(resourceNamesProvider);
      return ref.refresh(dnsZonesProvider.future);
    },
    children: [
      AppSection(
        title: 'Zones',
        subtitle: 'Domains Coolify can make records for.',
        padded: false,
        actions: [AppButton('Tokens', onPressed: () => context.push(Routes.settings('integration-tokens')))],
        child: AsyncView(
          value: ref.watch(dnsZonesProvider),
          onRetry: () => ref.invalidate(dnsZonesProvider),
          isEmpty: (z) => z.isEmpty,
          empty: const EmptyState(
            icon: LucideIcons.globe,
            title: 'No zones',
            text: 'Add a Cloudflare token first. Its zones show up here.',
          ),
          data: (zones) => AppRows(
            children: [
              for (final z in zones)
                AppRow(
                  title: z.zone,
                  subtitle: Text([?z.account, z.tokenName, count(z.records, 'managed record')].join(' · ')),
                  onTap: () => context.push(integrationTokenPath(z.tokenUuid)),
                ),
            ],
          ),
        ),
      ),
      AppGrid(
        minWidth: 420,
        children: [
          ResourceLinks(ResourceKind.application, page: (r) => Routes.application(r.uuid, tab: 'dns')),
          ResourceLinks(ResourceKind.service, page: (r) => serviceDnsPath(r.uuid)),
        ],
      ),
    ],
  );
}
