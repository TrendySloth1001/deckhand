import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/ui.dart';
import '../data/notifications.dart';
import '../data/website.dart';
import '../widgets/event_section.dart';

/// One notification channel: how it is reached, and what it sends.
class ChannelScreen extends ConsumerWidget {
  const ChannelScreen(this.channel, {super.key});
  final NotificationChannel channel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(channelProvider(channel));

    Future<void> save(Map<String, Object?> changes) async {
      await ref.read(notificationsRepositoryProvider).update(channel, changes);
      ref.invalidate(channelProvider(channel));
      ref.invalidate(channelsProvider);
    }

    return AppPage(
      title: '${channel.label} notifications',
      onRefresh: () => ref.refresh(channelProvider(channel).future),
      children: [
        AsyncView(
          value: value,
          onRetry: () => ref.invalidate(channelProvider(channel)),
          data: (settings) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (settings.hidesSecrets)
                const Padding(
                  padding: EdgeInsets.only(bottom: Gap.m),
                  child: Callout("Your token can't see secret values, so they are hidden. You can still replace them."),
                ),
              AppGrid(
                minWidth: 420,
                children: [
                  EditableSection(
                    title: channel.label,
                    subtitle: channel.help,
                    fields: settings.fields,
                    values: settings.values,
                    onSave: (changes) => save(settings.toApi(changes)),
                    footer: _SendTest(channel),
                  ),
                  EventSection(settings, onSave: save),
                  if (channel == NotificationChannel.telegram)
                    settings.topicFields.isEmpty
                        ? AppSection(
                            title: 'Forum topics',
                            child: Text('Turn on an event to choose its topic.', style: context.t.dim),
                          )
                        : EditableSection(
                            title: 'Forum topics',
                            subtitle: 'Optional. Send an event to a topic of your group, by its ID.',
                            fields: settings.topicFields,
                            values: settings.json,
                            onSave: save,
                          ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The API can't send a test, so this opens the page that can.
class _SendTest extends ConsumerWidget {
  const _SendTest(this.channel);
  final NotificationChannel channel;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.fromLTRB(Gap.m, Gap.xs, Gap.m, Gap.s),
    child: Align(
      alignment: Alignment.centerLeft,
      child: AppButton(
        'Send a test',
        icon: LucideIcons.externalLink,
        onPressed: () => openWebsite(context, ref, '/notifications/${channel.name}'),
      ),
    ),
  );
}
