import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/auth/session.dart';
import '../../../core/device/logos.dart';
import '../../../ui/ui.dart';
import '../data/resource_item.dart';
import '../resource_ref.dart';
import 'resource_tile.dart';

/// The logo of the first of [brands] and then [sites] that has one. Otherwise [icon], or the first letter of [name].
class AppLogo extends ConsumerWidget {
  const AppLogo(this.name, {super.key, this.brands = const [], this.sites = const [], this.icon, this.size = 32});
  final String name;

  /// Addresses as Coolify has them.
  final List<String?> sites;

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
    for (final key in {
      if (base != null)
        for (final b in brands) ...brandAddresses(base, b),
      for (final s in sites.take(6)) ?siteHost(s),
    }) {
      final found = ref.watch(logoProvider(key));
      logo = found.value;
      // The next is only asked when this one has nothing.
      if (logo != null || found.isLoading) break;
    }
    if (logo == null) return letter;
    final inner = logo.fills ? size : size * 0.68;
    return LogoTile(
      size: size,
      // Most logos are drawn for a light page.
      color: Colors.white,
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
