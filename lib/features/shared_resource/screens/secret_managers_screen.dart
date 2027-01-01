import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/integration_tokens.dart';
import '../data/resource_names.dart';
import '../data/secret_manager.dart';
import '../paths.dart';
import '../resource_ref.dart';
import '../sections/secret_manager_section.dart';
import '../widgets/resource_links.dart';

/// The secret managers of the team, and the resources that can read from one.
class SecretManagersScreen extends ConsumerWidget {
  const SecretManagersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    title: 'Secret managers',
    onRefresh: () {
      ref.invalidate(resourceNamesProvider);
      return ref.refresh(integrationTokensProvider.future);
    },
    children: [
      AppSection(
        title: 'Connected accounts',
        padded: false,
        actions: [AppButton('Tokens', onPressed: () => context.push(Routes.settings('integration-tokens')))],
        child: AsyncView(
          value: ref
              .watch(integrationTokensProvider)
              .whenData(
                (t) => [
                  for (final x in t)
                    if (x.givesSecrets) x,
                ],
              ),
          onRetry: () => ref.invalidate(integrationTokensProvider),
          isEmpty: (t) => t.isEmpty,
          empty: const EmptyState(
            icon: LucideIcons.keyRound,
            title: 'No secret managers',
            text: 'Add a Doppler, Infisical or HashiCorp Vault token first.',
          ),
          data: (tokens) => AppRows(
            children: [
              for (final t in tokens)
                AppRow(
                  title: t.name,
                  subtitle: Text(t.providerName),
                  onTap: () => context.push(integrationTokenPath(t.uuid)),
                ),
            ],
          ),
        ),
      ),
      const SectionHeading('Resources', subtitle: 'Open one to connect it or to import its keys.'),
      AppGrid(
        minWidth: 420,
        children: [for (final k in ResourceKind.values) ResourceLinks(k, page: secretManagerPath)],
      ),
    ],
  );
}

/// The secret manager of one resource. The same section is under its environment variables.
class ResourceSecretManagerScreen extends ConsumerWidget {
  const ResourceSecretManagerScreen(this.resource, {super.key});
  final ResourceRef resource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref
        .watch(resourceNamesProvider(resource.kind))
        .value
        ?.where((r) => r.uuid == resource.uuid)
        .firstOrNull
        ?.name;
    return AppPage(
      title: name ?? 'Secret manager',
      narrow: true,
      onRefresh: () => ref.refresh(secretSourceProvider(resource).future),
      children: [SecretManagerSection(resource)],
    );
  }
}
