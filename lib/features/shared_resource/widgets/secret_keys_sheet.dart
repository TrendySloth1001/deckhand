import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/ui.dart';
import '../data/envs.dart';
import '../data/secret_manager.dart';
import '../resource_ref.dart';

/// Lists the names in the secret manager. Values never reach the app.
Future<void> showSecretKeys(BuildContext context, WidgetRef ref, ResourceRef resource) async {
  await showAppSheet<void>(context, builder: (_) => _Keys(resource));
  if (context.mounted) ref.invalidate(envsProvider(EnvScope.resource(resource)));
}

class _Keys extends ConsumerStatefulWidget {
  const _Keys(this.resource);
  final ResourceRef resource;
  @override
  ConsumerState<_Keys> createState() => _KeysState();
}

class _KeysState extends ConsumerState<_Keys> {
  String _query = '', _problem = '';
  final _added = <String>{};

  Future<void> _add(String key) async {
    try {
      await ref.read(secretManagerProvider).addKey(widget.resource, key);
      if (!mounted) return;
      setState(() {
        _added.add(key);
        _problem = '';
      });
    } catch (e) {
      if (mounted) setState(() => _problem = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final have = {
      for (final e in ref.watch(envsProvider(EnvScope.resource(widget.resource))).value ?? const <EnvVar>[])
        if (!e.preview) e.key,
      ..._added,
    };
    return SheetBody(
      title: 'Keys',
      subtitle: 'Names only. The values stay in the secret manager.',
      child: AsyncView(
        value: ref.watch(secretKeysProvider(widget.resource)),
        onRetry: () => ref.invalidate(secretKeysProvider(widget.resource)),
        isEmpty: (k) => k.isEmpty,
        empty: const EmptyState(icon: LucideIcons.keyRound, title: 'No secrets found here'),
        data: (keys) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_problem.isNotEmpty) Callout(_problem, tone: Tone.error),
            if (keys.length > 8) SearchField(onChanged: (v) => setState(() => _query = v)),
            AppRows(
              children: [
                for (final k in keys)
                  if (k.toLowerCase().contains(_query.toLowerCase()))
                    AppRow(
                      title: k,
                      trailing: have.contains(k)
                          ? Text('Added', style: context.t.caption)
                          : checkEnvKey(k) != null
                          ? Text('Not a valid name', style: context.t.caption)
                          : AppButton('Add', onPressed: () => _add(k)),
                    ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
