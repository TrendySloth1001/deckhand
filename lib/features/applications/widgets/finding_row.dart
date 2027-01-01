import 'package:flutter/material.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/security.dart';
import 'links.dart';

class FindingRow extends StatelessWidget {
  const FindingRow(this.finding, {super.key});
  final Finding finding;

  String get _severity => '${finding.severity[0].toUpperCase()}${finding.severity.substring(1)}';

  Future<void> _open(BuildContext context) {
    final f = finding;
    return showAppSheet<void>(
      context,
      builder: (context) => SheetBody(
        title: f.id,
        subtitle: f.title,
        padded: false,
        child: AppRows(
          children: [
            DetailRow('Severity', null, child: StatusBadge.text(_severity, severityTone(f.severity))),
            if (f.exploited) const DetailRow('Known exploited', 'Attackers are using this, according to CISA.'),
            DetailRow('Package', '${f.package} ${f.version}', copyable: true),
            DetailRow('Fixed in', f.fixedIn, emptyText: 'No fix yet'),
            if (f.score != null) DetailRow('CVSS score', '${f.score}'),
            if (f.likelihood != null)
              DetailRow('Chance of an attack in 30 days', '${(f.likelihood! * 100).toStringAsFixed(1)}%'),
            if (f.image != null) DetailRow('Image', f.image, copyable: true),
            if (f.aliases.isNotEmpty) DetailRow('Also known as', f.aliases.join(', ')),
            if (f.ignored)
              DetailRow(
                'Ignored',
                [
                  f.ignoredFor ?? 'No reason given',
                  if (f.ignoredUntil != null) 'Until ${dateTime(f.ignoredUntil)}',
                ].join('\n'),
              ),
            if (isWebLink(f.link)) LinkRow(f.link!, label: 'Read more', subtitle: f.link),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = finding;
    return AppRow(
      title: f.package,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(f.id),
          Text(f.fixedIn == null ? '${f.version}, no fix yet' : '${f.version} → ${f.fixedIn}'),
          const SizedBox(height: 2),
          StatusBadge.text(
            [_severity, if (f.exploited) 'known exploited', if (f.ignored) 'ignored'].join(', '),
            f.ignored ? Tone.neutral : severityTone(f.severity),
            small: true,
          ),
        ],
      ),
      onTap: () => _open(context),
    );
  }
}
