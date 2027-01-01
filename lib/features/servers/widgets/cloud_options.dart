import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/auth/app_lock.dart';
import '../../../ui/ui.dart';
import '../data/cloud.dart';
import '../data/items.dart';

/// The choices that most people leave alone.
class CloudOptions {
  final switches = <String, bool>{};
  final extras = <String, Set<Object>>{};
  final script = TextEditingController();
  Object? postInstall;
  bool validate = true;

  void dispose() => script.dispose();

  Json body() => {
    ...switches,
    for (final e in extras.entries)
      if (e.value.isNotEmpty) e.key: e.value.toList(),
    if (script.text.trim().isNotEmpty) 'cloud_init_script': script.text,
    'post_install_script_id': ?postInstall,
    'instant_validate': validate,
  };
}

class CloudOptionsSection extends ConsumerWidget {
  const CloudOptionsSection({
    super.key,
    required this.provider,
    required this.catalog,
    required this.options,
    required this.onChanged,
  });
  final CloudProvider provider;
  final CloudCatalog catalog;
  final CloudOptions options;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppSection(
    title: 'Advanced options',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in provider.switches)
          AppSwitchRow(
            label: s.label,
            help: s.help,
            value: options.switches[s.field] ?? s.initial,
            onChanged: (v) {
              options.switches[s.field] = v;
              onChanged();
            },
          ),
        AppSwitchRow(
          label: 'Install Docker when it is ready',
          help: 'Also starts the proxy. Your token needs the deploy permission.',
          value: options.validate,
          onChanged: (v) {
            options.validate = v;
            onChanged();
          },
        ),
        for (final e in provider.extras.entries) _extras(context, e.key, e.value.$1, e.value.$2),
        if (catalog.unread.contains(postInstallScripts)) ...[
          const SizedBox(height: 12),
          Text('Post-install scripts', style: context.t.section),
          Text(_unread, style: context.t.caption),
        ],
        if (catalog.scripts.isNotEmpty) ...[
          const SizedBox(height: 12),
          AppSelect<Object>(
            label: 'Post-install script',
            options: [const Option('', 'None'), for (final s in catalog.scripts) Option(s.id, s.label)],
            value: options.postInstall ?? '',
            onChanged: (v) {
              options.postInstall = v == '' ? null : v;
              onChanged();
            },
          ),
        ],
        if (provider.cloudInit) ..._cloudInit(context, ref),
      ],
    ),
  );

  static const _unread = "Could not be read with this token. You can create the server without.";

  Widget _extras(BuildContext context, String field, String listName, String label) {
    final list = catalog.extras[field] ?? const <CloudExtra>[];
    final chosen = options.extras.putIfAbsent(field, () => {});
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: context.t.section),
          if (list.isEmpty)
            Text(catalog.unread.contains(listName) ? _unread : 'None in this account.', style: context.t.caption),
          for (final x in list)
            AppSwitchRow(
              label: x.label,
              help: x.help,
              value: chosen.contains(x.id),
              onChanged: (v) {
                v ? chosen.add(x.id) : chosen.remove(x.id);
                onChanged();
              },
            ),
        ],
      ),
    );
  }

  List<Widget> _cloudInit(BuildContext context, WidgetRef ref) {
    final saved = [
      for (final s in ref.watch(itemsProvider(ItemKind.cloudInit)).value ?? const <Json>[])
        // Without read:sensitive the script itself is missing, so there is nothing to fill in.
        if (s.str('script') != null) s,
    ];
    return [
      const SizedBox(height: 12),
      if (saved.isNotEmpty) ...[
        AppSelect<String>(
          label: 'Saved cloud-init script',
          hint: 'Fill in a saved script',
          options: [for (final s in saved) Option(s.str('uuid') ?? '', s.str('name') ?? 'Script')],
          value: saved.where((s) => s.str('script') == options.script.text).firstOrNull?.str('uuid'),
          onChanged: (v) async {
            // A script can hold passwords, and it shows here once it is filled in.
            if (!await ref.read(appLockProvider.notifier).confirm('Show this script') || !context.mounted) return;
            options.script.text = saved.firstWhere((s) => s.str('uuid') == v).str('script')!;
            onChanged();
          },
        ),
        const SizedBox(height: 12),
      ],
      AppTextField(
        label: 'Cloud-init script',
        controller: options.script,
        lines: 5,
        code: true,
        help: 'Runs as root on the new server the first time it starts.',
        onChanged: (_) => onChanged(),
      ),
    ];
  }
}
