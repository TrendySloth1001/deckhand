import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router.dart';
import '../../../ui/status.dart';
import '../../../ui/ui.dart' show LucideIcons;
import '../../shared_resource/shared_resource.dart';
import 'overview.dart';
import 'vulnerabilities.dart';

@immutable
class SearchHit {
  const SearchHit({
    required this.title,
    required this.route,
    required this.icon,
    this.subtitle,
    this.status,
    this.more = '',
  });
  final String title, route;
  final IconData icon;
  final String? subtitle;
  final ResourceStatus? status;

  /// Extra words to find it by.
  final String more;
}

@immutable
class SearchGroup {
  const SearchGroup(this.title, this.hits);
  final String title;
  final List<SearchHit> hits;
}

@immutable
class SearchIndex {
  const SearchIndex(this.groups, {this.loading = false, this.error});
  final List<SearchGroup> groups;
  final bool loading;
  final Object? error;

  /// Every word must be found. A name that starts with the text comes first.
  List<SearchGroup> find(String query) {
    final text = query.trim().toLowerCase();
    final words = text.split(RegExp(r'\s+'));
    int rank(SearchHit h) {
      final t = h.title.toLowerCase();
      return t.startsWith(text) ? 0 : (t.contains(text) ? 1 : 2);
    }

    final out = <SearchGroup>[];
    for (final g in groups) {
      final hits = [
        for (final h in g.hits)
          if (words.every('${h.title} ${h.subtitle ?? ''} ${h.more}'.toLowerCase().contains)) h,
      ];
      if (hits.isEmpty) continue;
      out.add(SearchGroup(g.title, [for (var r = 0; r < 3; r++) ...hits.where((h) => rank(h) == r)]));
    }
    return out;
  }
}

IconData kindIcon(ResourceKind kind) => switch (kind) {
  ResourceKind.application => LucideIcons.box,
  ResourceKind.database => LucideIcons.database,
  ResourceKind.service => LucideIcons.boxes,
};

final searchIndexProvider = Provider.autoDispose<SearchIndex>((ref) {
  final projects = ref.watch(allProjectsProvider);
  final servers = ref.watch(homeServersProvider);
  final resources = ref.watch(allResourcesProvider);
  final tags = ref.watch(allTagsProvider);
  // Only used to name the project of a resource, so its errors don't matter here.
  final places = ref.watch(securityOverviewProvider).value ?? const [];
  final projectNames = {for (final p in projects.value ?? const <ProjectSummary>[]) p.uuid: p.name};
  final projectOf = {for (final r in places) r.uuid: projectNames[r.projectUuid]};

  List<SearchHit> ofKind(ResourceKind kind) => [
    for (final r in resources.value ?? const <ResourceSummary>[])
      if (r.kind == kind)
        SearchHit(
          title: r.name,
          route: r.route,
          icon: kindIcon(kind),
          subtitle: [if (kind == ResourceKind.database) r.typeLabel, ?projectOf[r.uuid]].join(' · '),
          status: r.status,
          more: [r.typeLabel, r.description, r.domains, r.repository, r.uuid].nonNulls.join(' '),
        ),
  ];

  final sources = <AsyncValue<Object?>>[projects, servers, resources, tags];
  return SearchIndex(
    [
      SearchGroup('Projects', [
        for (final p in projects.value ?? const <ProjectSummary>[])
          SearchHit(
            title: p.name,
            route: Routes.project(p.uuid),
            icon: LucideIcons.layers,
            subtitle: p.description,
            more: p.uuid,
          ),
      ]),
      SearchGroup('Servers', [
        for (final s in servers.value ?? const <ServerSummary>[])
          SearchHit(
            title: s.name,
            route: Routes.server(s.uuid),
            icon: LucideIcons.server,
            subtitle: s.description,
            status: s.status,
            more: '${s.ip ?? ''} ${s.uuid}',
          ),
      ]),
      SearchGroup('Applications', ofKind(ResourceKind.application)),
      SearchGroup('Databases', ofKind(ResourceKind.database)),
      SearchGroup('Services', ofKind(ResourceKind.service)),
      SearchGroup('Tags', [
        for (final t in tags.value ?? const <({String uuid, String name})>[])
          SearchHit(title: t.name, route: Routes.settings('tags'), icon: LucideIcons.tag),
      ]),
      SearchGroup('Pages', appPages),
    ],
    loading: sources.any((s) => s.isLoading && !s.hasValue),
    error: sources.where((s) => s.hasError && !s.hasValue).firstOrNull?.error,
  );
});

final appPages = <SearchHit>[
  const SearchHit(
    title: 'Deploy from GitHub',
    route: Routes.import,
    icon: LucideIcons.folderGit2,
    more: 'import repository git new application',
  ),
  const SearchHit(title: 'All apps', route: Routes.apps, icon: LucideIcons.layoutGrid, more: 'applications services'),
  const SearchHit(title: 'Projects', route: Routes.projects, icon: LucideIcons.layers),
  const SearchHit(title: 'Servers', route: Routes.servers, icon: LucideIcons.server),
  const SearchHit(title: 'Activity', route: Routes.activity, icon: LucideIcons.rocket, more: 'deployments history'),
  const SearchHit(title: 'Terminal', route: Routes.terminal, icon: LucideIcons.terminal, more: 'ssh shell console'),
  const SearchHit(
    title: 'Vulnerabilities',
    route: Routes.vulnerabilities,
    icon: LucideIcons.shieldCheck,
    more: 'security cve image scan',
  ),
  const SearchHit(title: 'Audit log', route: Routes.audit, icon: LucideIcons.scrollText, more: 'events history who'),
  for (final (section, title, icon, more) in const [
    ('destinations', 'Destinations', LucideIcons.network, 'docker networks'),
    ('sources', 'Git sources', LucideIcons.gitBranch, 'git github gitlab gitea'),
    ('storages', 'Backup storage', LucideIcons.hardDrive, 's3 backups bucket'),
    ('shared-variables', 'Shared variables', LucideIcons.braces, 'environment env'),
    ('private-keys', 'Private keys', LucideIcons.keyRound, 'ssh security'),
    ('cloud-tokens', 'Cloud tokens', LucideIcons.cloud, 'hetzner provider'),
    ('cloud-init', 'Cloud-init scripts', LucideIcons.fileCode, 'server setup'),
    ('integration-tokens', 'Integration tokens', LucideIcons.plug, 'dns'),
    ('secret-managers', 'Secret managers', LucideIcons.lock, 'vault'),
    ('dns', 'DNS', LucideIcons.globe, 'zones domains records'),
    ('tags', 'Tags', LucideIcons.tag, 'labels'),
    ('notifications', 'Notifications', LucideIcons.bell, 'discord telegram slack pushover webhook email'),
    ('team', 'Team and members', LucideIcons.users, 'people'),
    ('instance', 'API and MCP', LucideIcons.plug, 'instance settings'),
    ('email', 'Email', LucideIcons.mail, 'smtp resend'),
    ('connections', 'Connections', LucideIcons.plug, 'sign out switch account token'),
    ('appearance', 'Appearance', LucideIcons.palette, 'theme dark light colour'),
    ('about', 'About', LucideIcons.info, 'version licence'),
  ])
    SearchHit(title: title, route: Routes.settings(section), icon: icon, more: more),
  const SearchHit(title: 'More', route: Routes.more, icon: LucideIcons.settings, more: 'settings menu'),
];

/// The bottom tabs are switched to; everything else opens on top, so Back returns to the search.
bool isMainTab(String route) =>
    const {Routes.home, Routes.apps, Routes.projects, Routes.servers, Routes.activity, Routes.more}.contains(route);
