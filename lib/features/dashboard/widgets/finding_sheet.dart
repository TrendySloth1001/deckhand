import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/vulnerabilities.dart';

Future<void> showFinding(BuildContext context, Finding f) => showAppSheet(
  context,
  builder: (sheet) => SheetBody(
    title: f.id,
    subtitle: f.title,
    padded: false,
    buttons: [
      if (f.advisory != null)
        AppButton(
          'Read the advisory',
          icon: LucideIcons.externalLink,
          expand: true,
          onPressed: () => runAction(context, () async {
            if (!await launchUrl(f.advisory!, mode: LaunchMode.externalApplication)) {
              throw const FormatException("The advisory couldn't be opened.");
            }
          }),
        ),
    ],
    child: AppRows(
      children: [
        DetailRow('Severity', null, child: StatusBadge.text(severityLabel(f.severity), severityTone(f.severity))),
        if (f.exploited) const DetailRow('Known exploited', 'Attackers are using this, according to CISA.'),
        DetailRow('Package', [f.package, f.version].join(' '), copyable: true),
        DetailRow('Fixed in', f.fixedIn, copyable: true, emptyText: 'No fix yet'),
        DetailRow('State', f.stateLabel),
        if (f.ignoreReason != null) DetailRow('Why it is ignored', f.ignoreReason),
        if (f.ignoredUntil != null) DetailRow('Ignored until', dateTime(f.ignoredUntil)),
        if (f.exploitChance != null)
          DetailRow(
            'Exploit likelihood',
            f.exploitChance! < 0.01 ? 'Under 1%' : percent(f.exploitChance! * 100),
            help: 'The chance that somebody uses this in the next 30 days (EPSS).',
          ),
        if (f.score != null) DetailRow('CVSS score', '${f.score}'),
        if (f.packageType != null) DetailRow('Package type', f.packageType),
        if (f.image != null) DetailRow('Image', f.image, copyable: true),
        if (f.aliases.isNotEmpty) DetailRow('Also known as', f.aliases.join(', ')),
      ],
    ),
  ),
);
