import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../ui/ui.dart';

bool isWebLink(String? url) => url != null && (url.startsWith('https://') || url.startsWith('http://'));

Future<void> openLink(BuildContext context, String url) async {
  var ok = false;
  if (isWebLink(url)) {
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      // Shown below: no browser, or an address the phone can't read.
    }
  }
  if (!ok && context.mounted) toast(context, "Couldn't open $url", tone: Tone.error);
}

/// Opens the only domain, or asks which one.
Future<void> openOneOf(BuildContext context, List<String> urls) async {
  final pick = urls.length == 1
      ? urls.first
      : (await pickOption<String>(context, title: 'Open', options: [for (final u in urls) Option(u, u)]))?.value;
  if (pick != null && context.mounted) await openLink(context, pick);
}

/// An address that opens in the browser.
class LinkRow extends StatelessWidget {
  const LinkRow(this.url, {super.key, this.label, this.subtitle});
  final String url;
  final String? label;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => AppRow(
    title: label ?? url,
    subtitle: subtitle == null ? null : Text(subtitle!),
    onTap: () => openLink(context, url),
    chevron: false,
    trailing: Icon(LucideIcons.externalLink, size: 15, color: context.c.fgFaint, semanticLabel: 'Opens in the browser'),
  );
}
