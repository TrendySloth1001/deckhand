import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_client.dart';
import '../../../core/auth/app_lock.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/application.dart';
import '../data/dns.dart';
import '../routes.dart';

/// DNS records that Coolify makes at Cloudflare for this application's domains.
class DnsTab extends ConsumerWidget {
  const DnsTab(this.app, {super.key});
  final AppInfo app;

  Future<void> _create(BuildContext context, WidgetRef ref, AppDns dns, DnsHost host) async {
    final writer = ref.read(dnsWriterProvider);
    final lock = ref.read(appLockProvider.notifier);
    final addresses = {?dns.address, ...dns.addresses};
    Future<void> send(Json body) async {
      try {
        await writer.create(app.uuid, body);
      } on ApiException catch (e) {
        final other = e.status == 409 ? e.conflicts.firstOrNull : null;
        if (other == null || !context.mounted) rethrow;
        final ok = await confirmAction(
          context,
          title: 'Replace the record?',
          text:
              '${host.hostname} already points to ${other.str('current')}. '
              'It would then point to ${other.str('proposed') ?? body['address']}.',
          button: 'Replace',
          danger: true,
        );
        if (ok == null || !await lock.confirm('Replace the DNS record')) {
          throw const ApiException(ApiErrorKind.validation, 'The record was left as it is.');
        }
        await writer.replace(app.uuid, {...body, 'record_id': other.str('record_id'), 'current': other.str('current')});
      }
    }

    final saved = await showFormSheet(
      context,
      title: 'Create DNS record',
      subtitle: host.hostname,
      saveLabel: 'Create',
      changesOnly: false,
      initial: {'address': addresses.firstOrNull, 'integration_token_uuid': host.providers.firstOrNull?.tokenUuid},
      fields: [
        if (addresses.length > 1)
          FieldSpec(
            'address',
            'Points to',
            kind: FieldKind.select,
            required: true,
            options: [for (final a in addresses) Option(a, a)],
          )
        else
          const FieldSpec('address', 'Points to', required: true, help: 'The public address of the server.'),
        if (host.providers.length > 1)
          FieldSpec(
            'integration_token_uuid',
            'Account',
            kind: FieldKind.select,
            required: true,
            options: [for (final p in host.providers) Option(p.tokenUuid, p.name, help: p.zone)],
          ),
      ],
      onSave: (v) => send({
        'hostname': host.hostname,
        for (final e in v.entries)
          if (e.value != null) e.key: e.value,
      }),
    );
    if (!saved || !context.mounted) return;
    ref.invalidate(appDnsProvider(app.uuid));
    toast(context, 'DNS record created', tone: Tone.success);
  }

  Future<void> _release(BuildContext context, WidgetRef ref, DnsHost host) async {
    final writer = ref.read(dnsWriterProvider);
    final ok = await confirmAction(
      context,
      title: 'Stop managing ${host.hostname}?',
      text: 'Coolify no longer looks after this DNS record. If the record is deleted, the domain stops working.',
      button: 'Stop managing',
      danger: true,
      options: const [
        ConfirmOption('delete', 'Also delete the record', help: 'Only if Coolify made it and nothing else uses it.'),
      ],
    );
    if (ok == null) return;
    final delete = ok.contains('delete');
    if (delete && !await ref.read(appLockProvider.notifier).confirm('Delete the DNS record')) return;
    if (!context.mounted) return;
    String? said;
    final done = await runAction(
      context,
      () async => said = await writer.release(app.uuid, host.hostname, deleteRecord: delete),
    );
    if (!done || !context.mounted) return;
    ref.invalidate(appDnsProvider(app.uuid));
    toast(context, said!);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncView(
    value: ref.watch(appDnsProvider(app.uuid)),
    onRetry: () => ref.invalidate(appDnsProvider(app.uuid)),
    isEmpty: (d) => d.hosts.isEmpty,
    empty: EmptyState(
      icon: LucideIcons.globe,
      title: 'No domains',
      text: 'Add a domain first. Its DNS record can then be made here.',
      action: AppButton('Domains', onPressed: () => context.push(applicationSettingsRoute(app.uuid, 'domains'))),
    ),
    data: (dns) => AppGrid(minWidth: 420, children: [for (final h in dns.hosts) _host(context, ref, dns, h)]),
  );

  Widget _host(BuildContext context, WidgetRef ref, AppDns dns, DnsHost h) => AppSection(
    title: h.hostname,
    padded: false,
    actions: [
      if (h.records.isNotEmpty)
        AppButton('Stop managing', onPressed: () => _release(context, ref, h))
      else if (h.providers.isNotEmpty)
        AppButton('Create record', onPressed: () => _create(context, ref, dns, h)),
    ],
    child: AppRows(
      children: [
        if (h.records.isEmpty)
          DetailRow(
            'Record',
            h.providers.isEmpty
                ? 'Coolify has no access to the DNS of this domain. Point it to ${dns.address ?? 'your server'} yourself.'
                : 'Not managed by Coolify',
          ),
        for (final r in h.records) ...[
          DetailRow('${r.type} record', r.address, copyable: true),
          DetailRow('Made by', r.owned ? 'Coolify' : 'Someone else. Coolify only watches it.'),
        ],
        if (h.providers.isEmpty)
          AppRow(
            title: 'Connect Cloudflare',
            subtitle: const Text('Coolify can then make the record for you.'),
            onTap: () => context.push(Routes.settings('integration-tokens')),
          )
        else
          for (final p in h.providers) DetailRow('Account', '${p.name} (${p.zone})'),
      ],
    ),
  );
}
