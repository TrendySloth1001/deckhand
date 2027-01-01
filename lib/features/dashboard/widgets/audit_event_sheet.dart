import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/json.dart';
import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/audit.dart';
import '../data/words.dart';

Future<void> showAuditEvent(BuildContext context, AuditEvent e) {
  final route = e.resourceRoute;
  final resource = [if (e.resourceType != null) headline(e.resourceType!), ?e.resourceName].join(': ');
  return showAppSheet(
    context,
    builder: (sheet) => SheetBody(
      title: e.title,
      subtitle: dateTime(e.at),
      padded: false,
      buttons: [
        if (route != null)
          AppButton(
            'Open ${e.resourceName ?? 'resource'}',
            expand: true,
            onPressed: () {
              Navigator.pop(sheet);
              context.push(route);
              return null;
            },
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppRows(
            children: [
              DetailRow('Who', e.actor),
              if (e.raw.str('actor_email') != null) DetailRow('Email', e.raw.str('actor_email')),
              if (e.raw.str('actor_token_name') != null) DetailRow('API token', e.raw.str('actor_token_name')),
              if (resource.isNotEmpty) DetailRow('What', resource),
              DetailRow('Event', e.event, copyable: true),
              DetailRow('Source', auditSourceLabel(e.source)),
              if (e.raw.str('ip_address') != null) DetailRow('IP address', e.raw.str('ip_address'), copyable: true),
              if (e.raw.str('user_agent') != null) DetailRow('Device', e.raw.str('user_agent')),
              for (final c in e.changes)
                DetailRow(c.field, c.before == null ? c.after ?? 'Empty' : '${c.before} → ${c.after ?? 'Empty'}'),
              if (e.metadata != null)
                DetailRow('More details', const JsonEncoder.withIndent('  ').convert(e.metadata), code: true),
            ],
          ),
          if (!e.isComplete)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Callout('Changes, email and IP address are only shown to tokens with read:sensitive.'),
            ),
        ],
      ),
    ),
  );
}
