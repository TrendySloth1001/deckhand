import 'package:flutter/material.dart';

import '../../../core/api/json.dart';
import '../../../ui/ui.dart';
import '../data/notifications.dart';

/// Which events a channel sends: a list of what is on and off, with one Edit button for all of them.
class EventSection extends StatelessWidget {
  const EventSection(this.settings, {super.key, required this.onSave});
  final ChannelSettings settings;
  final Future<void> Function(Map<String, Object?> changes) onSave;

  Future<void> _edit(BuildContext context, List<FieldSpec> fields) async {
    final saved = await showFormSheet(
      context,
      title: 'Notification events',
      subtitle: settings.channel.label,
      fields: fields,
      initial: {for (final f in fields) f.key: settings.json.boolean(f.key)},
      onSave: onSave,
    );
    if (saved && context.mounted) toast(context, 'Saved', tone: Tone.success);
  }

  @override
  Widget build(BuildContext context) {
    final fields = settings.eventFields;
    final known = {for (final f in fields) f.key: f};
    final grouped = {
      for (final MapEntry(key: group, value: events) in notificationEvents.entries)
        group: [for (final e in events) ?known.remove(e.key(settings.channel))],
    };
    // What is left belongs to no event, such as the commit details in emails.
    if (known.isNotEmpty) grouped['Content'] = known.values.toList();
    final on = settings.knownEvents.where(settings.isOn).length;
    return AppSection(
      title: 'Notification events',
      subtitle: '$on of ${settings.knownEvents.length} on',
      padded: false,
      actions: [AppButton('Edit', icon: LucideIcons.pencil, onPressed: () => _edit(context, fields))],
      child: AppRows(
        children: [
          for (final MapEntry(key: group, value: list) in grouped.entries)
            if (list.isNotEmpty) _Group(group, [for (final f in list) (f, settings.json.boolean(f.key) == true)]),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.title, this.events);
  final String title;
  final List<(FieldSpec, bool)> events;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Gap.m, 10, Gap.m, 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(title, style: context.t.caption)),
        for (final (field, on) in events)
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      field.label,
                      style: on ? context.t.body : context.t.body.copyWith(color: context.c.fgDim),
                    ),
                  ),
                  const SizedBox(width: Gap.s),
                  StatusBadge.text(on ? 'On' : 'Off', on ? Tone.success : Tone.neutral),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
