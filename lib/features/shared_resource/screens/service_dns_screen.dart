import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/auth/app_lock.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/dns.dart';
import '../data/resource_names.dart';
import '../resource_ref.dart';
import '../widgets/common.dart';

/// DNS records for the domains of a service.
class ServiceDnsScreen extends ConsumerWidget {
  const ServiceDnsScreen(this.uuid, {super.key});
  final String uuid;

  Future<void> _create(BuildContext context, WidgetRef ref, ServiceDns dns, DnsHost host) async {
    final writer = ref.read(serviceDnsWriterProvider);
    final lock = ref.read(appLockProvider.notifier);
    Future<void> send(Json body) async {
      try {
        await writer.create(uuid, body);
      } on ApiException catch (e) {
        final other = e.conflicts.firstOrNull;
        if (other == null || !context.mounted) rethrow;
        final ok = await confirmAction(
          context,
          title: 'Replace the record?',
          text: '${host.hostname} points to ${other.str('current')} now. It would point to ${other.str('proposed')}.',
          button: 'Replace',
          danger: true,
        );
        if (ok == null || !await lock.confirm('Replace the record of ${host.hostname}')) {
          throw const FormatException('The record was left as it is.');
        }
        await writer.replace(uuid, {...body, 'record_id': other.str('record_id'), 'current': other.str('current')});
      }
    }

    final ok = await showFormSheet(
      context,
      title: 'Create DNS record',
      subtitle: host.hostname,
      saveLabel: 'Create',
      changesOnly: false,
      initial: {'address': dns.addresses.firstOrNull, 'integration_token_uuid': host.providers.first.tokenUuid},
      fields: [
        FieldSpec(
          'address',
          'Points to',
          required: true,
          help: [
            'The public address of the server.',
            if (dns.addresses.length > 1) 'It has: ${dns.addresses.join(', ')}.',
          ].join(' '),
        ),
        FieldSpec(
          'integration_token_uuid',
          'Token',
          kind: FieldKind.select,
          required: true,
          options: [for (final p in host.providers) Option(p.tokenUuid, p.name, help: p.zone)],
        ),
      ],
      onSave: (v) => send({...v, 'hostname': host.hostname}),
    );
    if (!ok || !context.mounted) return;
    ref.invalidate(serviceDnsProvider(uuid));
    toast(context, 'DNS record created', tone: Tone.success);
  }

  Future<void> _release(BuildContext context, WidgetRef ref, DnsHost host) async {
    final writer = ref.read(serviceDnsWriterProvider);
    final lock = ref.read(appLockProvider.notifier);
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
    if (ok.contains('delete') && !await lock.confirm('Delete the record of ${host.hostname}')) return;
    if (!context.mounted) return;
    var said = '';
    final done = await runAction(
      context,
      () async => said = await writer.release(uuid, host.hostname, deleteRecord: ok.contains('delete')),
    );
    if (!done || !context.mounted) return;
    ref.invalidate(serviceDnsProvider(uuid));
    toast(context, said);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = serviceDnsProvider(uuid);
    final name = ref
        .watch(resourceNamesProvider(ResourceKind.service))
        .value
        ?.where((s) => s.uuid == uuid)
        .firstOrNull
        ?.name;
    return AppPage(
      title: 'DNS',
      subtitle: name == null ? null : Text(name),
      onRefresh: () => ref.refresh(provider.future),
      children: [
        AsyncView(
          value: ref.watch(provider),
          onRetry: () => ref.invalidate(provider),
          isEmpty: (d) => d.hosts.isEmpty,
          empty: EmptyState(
            icon: LucideIcons.globe,
            title: 'No domains',
            text: 'Give a part of this service a domain first.',
            action: AppButton('Open service', onPressed: () => context.push(Routes.service(uuid))),
          ),
          data: (dns) => AppGrid(minWidth: 420, children: [for (final h in dns.hosts) _host(context, ref, dns, h)]),
        ),
      ],
    );
  }

  Widget _host(BuildContext context, WidgetRef ref, ServiceDns dns, DnsHost h) => AppSection(
    title: h.hostname,
    padded: false,
    child: AppRows(
      children: [
        for (final r in h.records) ...[
          DetailRow('${r.type} record', r.address, copyable: true),
          DetailRow('Made by', r.owned ? 'Coolify' : 'Someone else. Coolify only watches it.'),
        ],
        if (h.records.isEmpty)
          Note(
            h.providers.isEmpty
                ? 'No connected DNS token has a zone for this domain. Point it to ${dns.addresses.firstOrNull ?? 'the server'} yourself.'
                : 'Coolify manages no record for this domain.',
          ),
        if (h.records.isNotEmpty)
          ButtonWrap([AppButton('Stop managing', onPressed: () => _release(context, ref, h))])
        else if (h.providers.isNotEmpty)
          ButtonWrap([AppButton('Create record', onPressed: () => _create(context, ref, dns, h))]),
      ],
    ),
  );
}
