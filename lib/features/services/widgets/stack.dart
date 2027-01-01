import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../ui/ui.dart';

/// Sections under each other, spaced as in [AppPage].
class SectionStack extends StatelessWidget {
  const SectionStack({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: Gap.m), w],
    ],
  );
}

Future<void> openLink(BuildContext context, String url) async {
  var opened = false;
  try {
    opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {
    // Said below.
  }
  if (!opened && context.mounted) toast(context, "Couldn't open this link.", tone: Tone.error);
}

/// Opens the only link at once, or asks which one.
class LinksButton extends StatelessWidget {
  const LinksButton(this.links, {super.key});
  final List<String> links;

  @override
  Widget build(BuildContext context) => AppIconButton(
    LucideIcons.externalLink,
    label: 'Open links',
    onPressed: () => links.length == 1
        ? openLink(context, links.single)
        : showActions(
            context,
            title: 'Links',
            actions: [for (final l in links) SheetAction(l, LucideIcons.globe, () => openLink(context, l))],
          ),
  );
}
