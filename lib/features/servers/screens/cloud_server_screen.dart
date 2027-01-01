import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/json.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/cloud.dart';
import '../data/items.dart';
import '../widgets/cloud_form.dart';

/// Creating a server at a cloud provider: first the account, then what to buy.
class CloudServerScreen extends ConsumerStatefulWidget {
  const CloudServerScreen(this.provider, {super.key});
  final CloudProvider provider;
  @override
  ConsumerState<CloudServerScreen> createState() => _CloudServerScreenState();
}

class _CloudServerScreenState extends ConsumerState<CloudServerScreen> {
  String? _token;

  CloudProvider get _p => widget.provider;

  @override
  Widget build(BuildContext context) {
    final tokens = ref.watch(itemsProvider(ItemKind.cloudToken));
    final mine = [
      for (final t in tokens.value ?? const <Json>[])
        if (t.str('provider') == _p.name) t,
    ];
    final token = _token ?? (mine.length == 1 ? mine.first.str('uuid') : null);
    return AppPage(
      title: 'New ${_p.label} server',
      narrow: true,
      children: [
        AsyncView(
          value: tokens,
          onRetry: () => ref.invalidate(itemsProvider(ItemKind.cloudToken)),
          isEmpty: (_) => mine.isEmpty,
          empty: EmptyState(
            icon: LucideIcons.keyRound,
            title: 'No ${_p.label} token yet',
            text: 'Add an API token of your ${_p.label} account first. Coolify uses it to create the server.',
            action: AppButton('Open cloud tokens', onPressed: () => context.push(Routes.settings('cloud-tokens'))),
          ),
          data: (_) => AppSection(
            title: 'Account',
            child: AppSelect<String>(
              label: '${_p.label} token',
              options: [for (final t in mine) Option(t.str('uuid') ?? '', t.str('name') ?? _p.label)],
              value: token,
              onChanged: (v) => setState(() => _token = v),
            ),
          ),
        ),
        if (token != null)
          AsyncView(
            value: ref.watch(cloudCatalogProvider((_p, token))),
            onRetry: () => ref.invalidate(cloudCatalogProvider((_p, token))),
            data: (catalog) => CloudForm(key: ValueKey(token), provider: _p, tokenUuid: token, catalog: catalog),
          ),
      ],
    );
  }
}
