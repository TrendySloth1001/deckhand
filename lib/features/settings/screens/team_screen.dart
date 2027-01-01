import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/team.dart';
import '../data/website.dart';
import '../widgets/rows.dart';

/// The team the token belongs to, and who is in it.
class TeamScreen extends ConsumerWidget {
  const TeamScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    title: 'Team and members',
    onRefresh: () {
      ref.invalidate(teamMembersProvider);
      return ref.refresh(teamProvider.future);
    },
    children: [
      AppGrid(
        minWidth: 420,
        children: [
          AsyncView(
            value: ref.watch(teamProvider),
            onRetry: () => ref.invalidate(teamProvider),
            data: _TeamDetails.new,
          ),
          AsyncView(
            value: ref.watch(teamMembersProvider),
            loading: const SkeletonList(rows: 3),
            onRetry: () => ref.invalidate(teamMembersProvider),
            data: _Members.new,
          ),
          const AppSection(
            title: 'On the website',
            subtitle: "Coolify's API can't change these.",
            padded: false,
            child: AppRows(
              children: [
                WebsiteRow('Members and invitations', Website.members, help: 'Invite, remove, and change roles'),
                WebsiteRow('Team name and sign-in rules', Website.team),
              ],
            ),
          ),
        ],
      ),
    ],
  );
}

class _TeamDetails extends ConsumerWidget {
  const _TeamDetails(this.team);
  final Team team;

  static const _settings = [
    FieldSpec(
      'is_build_server_fallback_enabled',
      'Build server fallback',
      kind: FieldKind.select,
      help: 'What happens when an application uses a build server, but none can be used.',
      options: [Option(true, 'Build on the deployment server'), Option(false, 'Fail the deployment')],
    ),
    FieldSpec(
      'scan_images_on_new_servers',
      'Scan images on new servers',
      kind: FieldKind.toggle,
      help: 'Turns on image scanning for servers added from now on.',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final json = team.json;
    return EditableSection(
      title: 'General',
      fields: [
        const FieldSpec('name', 'Name', editable: false),
        const FieldSpec('description', 'Description', editable: false),
        for (final f in _settings)
          if (json.containsKey(f.key)) f,
      ],
      values: {
        'name': team.name,
        'description': json.str('description'),
        for (final f in _settings) f.key: json.boolean(f.key),
      },
      onSave: (changes) async {
        await ref.read(teamRepositoryProvider).update(changes);
        ref.invalidate(teamProvider);
      },
      footer: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.m, Gap.xs, Gap.m, 10),
        child: Text('Created ${dateTime(json.date('created_at'))}', style: context.t.caption),
      ),
    );
  }
}

class _Members extends StatefulWidget {
  const _Members(this.members);
  final List<TeamMember> members;
  @override
  State<_Members> createState() => _MembersState();
}

class _MembersState extends State<_Members> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final all = widget.members;
    final without = all.where((m) => m.twoStepLogin == false).length;
    final shown = [
      for (final m in all)
        if ('${m.name} ${m.email}'.toLowerCase().contains(_query.toLowerCase())) m,
    ];
    return AppSection(
      title: 'Members',
      subtitle: [count(all.length, 'member'), if (without > 0) '$without without two-step login'].join(' · '),
      padded: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (all.length > 8)
            Padding(
              padding: const EdgeInsets.all(Gap.m),
              child: SearchField(hint: 'Search members', onChanged: (v) => setState(() => _query = v)),
            ),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.all(Gap.m),
              child: Text(all.isEmpty ? 'No members to show.' : 'Nobody matches.', style: context.t.dim),
            ),
          AppRows(
            children: [
              for (final m in shown)
                AppRow(
                  leading: const RowIcon(LucideIcons.user),
                  title: m.name,
                  subtitle: Text(m.email),
                  trailing: switch (m.twoStepLogin) {
                    null => null,
                    true => StatusBadge.text('Two-step', Tone.success),
                    false => StatusBadge.text('No two-step', Tone.warning),
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}
