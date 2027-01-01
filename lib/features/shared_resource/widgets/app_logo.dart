import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/auth/session.dart';
import '../../../core/device/logos.dart';
import '../../../ui/ui.dart';
import '../data/resource_item.dart';
import '../resource_ref.dart';
import 'resource_tile.dart';

/// The logo of the first of [brands], [sites] and [relatives] that has one. Otherwise that of what it is made with,
/// then [icon], or the first letter of [name].
class AppLogo extends ConsumerWidget {
  const AppLogo(
    this.name, {
    super.key,
    this.brands = const [],
    this.sites = const [],
    this.relatives = const [],
    this.builtWith,
    this.icon,
    this.size = 32,
  });
  final String name;

  /// Addresses as Coolify has them.
  final List<String?> sites;
  final List<String> relatives;

  /// A technology to fall back on when the website doesn't say.
  final String? builtWith;

  /// Products such as `redis`, whose logos the person's own Coolify has.
  final List<String> brands;
  final IconData? icon;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final letter = icon == null
        ? Monogram(name, size: size)
        : LogoTile(
            size: size,
            child: Icon(icon, size: size / 2, color: context.c.fgDim),
          );
    final base = brands.isEmpty ? null : ref.watch(sessionProvider.select((s) => s.value?.active?.baseUrl));
    Logo? logo;
    String? tech;
    for (final (key, own) in [
      if (base != null)
        for (final b in brands)
          for (final a in brandAddresses(base, b)) (a, false),
      for (final s in sites.take(6))
        if (siteHost(s) case final h?) (h, ownsSite(s)),
      for (final h in {for (final s in relatives.take(4)) ?siteHost(s)}) (h, false),
    ]) {
      final found = ref.watch(siteLookProvider(key));
      // The next is only asked when this one has nothing.
      if (found.isLoading) return letter;
      logo = found.value?.logo;
      if (logo != null) break;
      if (own) tech ??= found.value?.tech;
    }
    if (logo == null) {
      final made = tech ?? builtWith;
      return made == null ? letter : TechLogo(made, size: size);
    }
    final inner = logo.fills ? size : size * 0.68;
    return LogoTile(
      size: size,
      // Most logos are drawn for a light page, and some for a dark one.
      color: logo.pale ? const Color(0xFF18181B) : Colors.white,
      child: logo.isSvg
          ? SvgPicture.memory(logo.bytes, width: inner, height: inner, errorBuilder: (_, _, _) => letter)
          : Image.memory(
              logo.bytes,
              width: inner,
              height: inner,
              cacheWidth: (inner * MediaQuery.devicePixelRatioOf(context)).ceil(),
              fit: BoxFit.contain,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => letter,
            ),
    );
  }
}

/// The logo of an app, or the icon for a database.
class ResourceLogo extends StatelessWidget {
  const ResourceLogo(this.resource, {super.key, this.size = 32});
  final ResourceItem resource;
  final double size;

  @override
  Widget build(BuildContext context) => AppLogo(
    resource.name,
    brands: [?resource.brand],
    sites: [resource.domain],
    relatives: resource.relatives,
    builtWith: resource.build,
    icon: resource.kind == ResourceKind.database ? resource.kind.icon : null,
    size: size,
  );
}

/// The same for places that only know the uuid, such as a deployment.
class LogoById extends ConsumerWidget {
  const LogoById(this.uuid, this.name, {super.key, this.size = 32});
  final String? uuid;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(resourcesOnceProvider).value?[uuid];
    return r == null ? Monogram(name, size: size) : ResourceLogo(r, size: size);
  }
}

/// What the website at [domain] is made with, when it is the app's own and says so. A name in [techNames].
String? techAt(WidgetRef ref, String? domain) {
  final host = ownsSite(domain) ? siteHost(domain) : null;
  return host == null ? null : ref.watch(siteLookProvider(host)).value?.tech;
}

/// What an app is made with, for the line under its name. Its type as long as that isn't known.
class MadeWith extends ConsumerWidget {
  const MadeWith(this.resource, {super.key});
  final ResourceItem resource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tech = resource.kind == ResourceKind.application ? techAt(ref, resource.domain) : null;
    if (tech == null) return Text(resource.type, maxLines: 1, overflow: TextOverflow.ellipsis);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        TechLogo(tech, size: 15),
        Flexible(child: Text(techNames[tech]!, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}
