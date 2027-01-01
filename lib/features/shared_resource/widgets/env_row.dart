import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/ui.dart';
import '../data/envs.dart';
import 'common.dart';
import 'env_form.dart';

/// A variable: its name and kind, and its details once tapped.
class EnvRow extends ConsumerWidget {
  const EnvRow({super.key, required this.scope, required this.env, required this.open, required this.onTap});
  final EnvScope scope;
  final EnvVar env;
  final bool open;
  final VoidCallback onTap;

  String get _flags => [
    if (env.reference != null) 'Uses ${env.reference}',
    if (env.managed) 'Set by Coolify',
    if (env.locked) 'Locked',
    if (env.required) 'Required',
    if (env.multiline) 'Multiline',
    if (env.literal) 'Literal',
    if (scope.application && !env.managed)
      switch ((env.buildtime, env.runtime)) {
        (true, true) => 'Build time and runtime',
        (true, false) => 'Build time only',
        (false, true) => 'Runtime only',
        _ => 'Not used anywhere',
      },
    if (!env.valueHidden && (env.value ?? '').isEmpty) 'Empty',
  ].join(' · ');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.m, vertical: 9),
                child: Row(
                  children: [
                    if (env.locked)
                      Padding(
                        padding: const EdgeInsets.only(right: Gap.s),
                        child: Icon(LucideIcons.lock, size: 14, color: c.fgFaint),
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            env.key,
                            maxLines: open ? null : 1,
                            overflow: open ? null : TextOverflow.ellipsis,
                            style: context.t.code.copyWith(fontSize: 13, color: c.fg),
                          ),
                          if (_flags.isNotEmpty) Text(_flags, style: context.t.caption),
                          if (env.comment != null && !open)
                            Text(env.comment!, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t.caption),
                        ],
                      ),
                    ),
                    Icon(open ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 16, color: c.fgFaint),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (open) ...[
          if (env.valueHidden)
            DetailRow('Value', null, emptyText: env.locked ? 'Locked. It can be replaced.' : 'Hidden from this token.')
          else
            DetailRow('Value', env.value, secret: true, emptyText: 'Empty'),
          if (env.comment != null) DetailRow('Comment', env.comment),
          ButtonWrap([
            if (!env.managed)
              AppButton('Edit', icon: LucideIcons.pencil, onPressed: () => editEnv(context, ref, scope, env)),
            if (!env.managed && !env.locked) AppButton('Lock', onPressed: () => lockEnv(context, ref, scope, env)),
            AppButton('Delete', kind: ButtonKind.danger, onPressed: () => deleteEnv(context, ref, scope, env)),
          ]),
        ],
      ],
    );
  }
}

/// A searchable list of variables.
class EnvList extends StatefulWidget {
  const EnvList({super.key, required this.scope, required this.envs, required this.empty});
  final EnvScope scope;
  final List<EnvVar> envs;
  final Widget empty;

  @override
  State<EnvList> createState() => _EnvListState();
}

class _EnvListState extends State<EnvList> {
  String _query = '';
  String? _open;

  @override
  Widget build(BuildContext context) {
    if (widget.envs.isEmpty) return widget.empty;
    final q = _query.trim().toLowerCase();
    final found = [
      for (final e in widget.envs)
        if (e.key.toLowerCase().contains(q) || (e.comment ?? '').toLowerCase().contains(q)) e,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.envs.length > 5)
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.m, Gap.xs, Gap.m, Gap.s),
            child: SearchField(hint: 'Search variables', onChanged: (v) => setState(() => _query = v)),
          ),
        if (found.isEmpty) const Note('No variables match.'),
        AppRows(
          children: [
            for (final e in found)
              EnvRow(
                key: ValueKey(e.id),
                scope: widget.scope,
                env: e,
                open: _open == e.id,
                onTap: () => setState(() => _open = _open == e.id ? null : e.id),
              ),
          ],
        ),
      ],
    );
  }
}
