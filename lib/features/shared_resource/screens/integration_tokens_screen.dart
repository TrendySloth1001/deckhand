import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/dns.dart';
import '../data/integration_tokens.dart';
import '../paths.dart';
import '../widgets/common.dart';
import '../widgets/integration_token_form.dart';

/// Tokens for Cloudflare and for secret managers.
class IntegrationTokensScreen extends ConsumerWidget {
  const IntegrationTokensScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    title: 'Integration tokens',
    narrow: true,
    onRefresh: () => ref.refresh(integrationTokensProvider.future),
    actions: [AppIconButton(LucideIcons.plus, label: 'Add token', onPressed: () => addIntegrationToken(context, ref))],
    children: [
      AsyncView(
        value: ref.watch(integrationTokensProvider),
        onRetry: () => ref.invalidate(integrationTokensProvider),
        isEmpty: (t) => t.isEmpty,
        empty: EmptyState(
          icon: LucideIcons.keyRound,
          title: 'No integration tokens',
          text: 'Connect Cloudflare for DNS, or a secret manager for variables.',
          action: AppButton('Add token', onPressed: () => addIntegrationToken(context, ref)),
        ),
        data: (tokens) => AppSection(
          title: count(tokens.length, 'token'),
          padded: false,
          child: AppRows(
            children: [
              for (final t in tokens)
                AppRow(
                  title: t.name,
                  subtitle: Text('${t.providerName} · ${t.capabilityText}'),
                  onTap: () => context.push(integrationTokenPath(t.uuid)),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

class IntegrationTokenScreen extends ConsumerWidget {
  const IntegrationTokenScreen(this.uuid, {super.key});
  final String uuid;

  Future<void> _sync(BuildContext context, WidgetRef ref) async {
    final repository = ref.read(integrationTokenRepositoryProvider);
    var found = 0;
    if (!await runAction(context, () async => found = await repository.syncZones(uuid)) || !context.mounted) return;
    ref.invalidate(integrationTokenProvider(uuid));
    ref.invalidate(dnsZonesProvider);
    toast(context, 'Found ${count(found, 'zone')}', tone: Tone.success);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, IntegrationToken t) async {
    final repository = ref.read(integrationTokenRepositoryProvider);
    final ok = await confirmDelete(
      context,
      ref,
      title: 'Delete this token?',
      text: 'Coolify can no longer use it. The token itself keeps working until you remove it at ${t.providerName}.',
      name: t.name,
    );
    if (ok == null || !context.mounted) return;
    if (!await runAction(context, () => repository.delete(uuid), done: 'Token deleted') || !context.mounted) return;
    ref.invalidate(integrationTokensProvider);
    context.pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = integrationTokenProvider(uuid);
    final value = ref.watch(provider);
    return AppPage(
      title: value.value?.name ?? 'Integration token',
      narrow: true,
      onRefresh: () {
        ref.invalidate(dnsZonesProvider);
        return ref.refresh(provider.future);
      },
      children: [
        AsyncView(
          value: value,
          onRetry: () => ref.invalidate(provider),
          data: (t) => SectionColumn([
            AppSection(
              title: 'Details',
              padded: false,
              actions: [
                AppButton('Edit', icon: LucideIcons.pencil, onPressed: () => editIntegrationToken(context, ref, t)),
              ],
              child: AppRows(
                children: [
                  DetailRow('Name', t.name),
                  DetailRow('Provider', t.providerName),
                  DetailRow('Used for', t.capabilityText),
                  const DetailRow('Token', null, emptyText: 'Set. Coolify never shows it again.'),
                  if (t.isCloudflare) ...[
                    _onOff('automatic_dns', 'Make DNS records automatically', t.automaticDns),
                    _onOff('proxied_dns', 'Use the Cloudflare proxy', t.proxiedDns),
                  ],
                  DetailRow('Added', dateTime(t.createdAt)),
                ],
              ),
            ),
            if (t.isCloudflare) _zones(context, ref, t),
            DangerZone(
              title: 'Delete token',
              text: 'A token that a resource still uses can\'t be deleted.',
              action: AppButton('Delete token', kind: ButtonKind.danger, onPressed: () => _delete(context, ref, t)),
            ),
          ]),
        ),
      ],
    );
  }

  Widget _onOff(String key, String label, bool? on) =>
      DetailRow.forField(FieldSpec(key, label, kind: FieldKind.toggle), on == true);

  Widget _zones(BuildContext context, WidgetRef ref, IntegrationToken t) => AppSection(
    title: 'DNS zones',
    subtitle: 'Last read ${timeAgo(t.syncedAt)}',
    padded: false,
    actions: [AppButton('Sync', icon: LucideIcons.refreshCw, onPressed: () => _sync(context, ref))],
    child: AsyncView(
      value: ref
          .watch(dnsZonesProvider)
          .whenData(
            (z) => [
              for (final x in z)
                if (x.tokenUuid == uuid) x,
            ],
          ),
      loading: const SkeletonList(rows: 2),
      onRetry: () => ref.invalidate(dnsZonesProvider),
      isEmpty: (z) => z.isEmpty,
      empty: const Note('No zones. Check what this token may see at Cloudflare, then sync.'),
      data: (zones) => AppRows(
        children: [for (final z in zones) AppRow(title: z.zone, subtitle: Text(count(z.records, 'managed record')))],
      ),
    ),
  );
}
