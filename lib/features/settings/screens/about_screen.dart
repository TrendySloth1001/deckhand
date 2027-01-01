import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session.dart';
import '../../../ui/ui.dart';
import '../data/instance.dart';
import '../data/website.dart';
import '../widgets/rows.dart';

class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(appVersionProvider).value;
    return AppPage(
      title: 'About',
      onRefresh: () => ref.refresh(instanceStateProvider.future),
      children: [
        AppGrid(
          minWidth: 420,
          children: [
            AppSection(
              title: 'Deckhand',
              padded: false,
              child: AppRows(
                children: [
                  DetailRow('Version', version, emptyText: 'Unknown'),
                  Padding(
                    padding: const EdgeInsets.all(Gap.m),
                    child: Text(
                      "Deckhand is an unofficial app. It isn't made by Coolify or affiliated with it.",
                      style: context.t.dim,
                    ),
                  ),
                  AppRow(
                    title: 'Open source licences',
                    onTap: () =>
                        showLicensePage(context: context, applicationName: 'Deckhand', applicationVersion: version),
                  ),
                ],
              ),
            ),
            const _Coolify(),
            const AppSection(
              title: 'How your token is kept safe',
              child: Lines([
                "It is stored in the phone's own secure storage. A backup can't carry it to another phone.",
                'It is only ever sent to the address you entered, over an encrypted connection.',
                'The app opens locked, and locks again after a minute away.',
                'Deckhand has no servers and collects nothing.',
                'If you lose this phone, revoke the token in Coolify.',
              ]),
            ),
            const AppSection(
              title: 'Only on the website',
              subtitle: "Coolify's API can't do these.",
              padded: false,
              child: AppRows(
                children: [
                  WebsiteRow('API tokens', Website.apiTokens, help: 'Create and revoke'),
                  WebsiteRow('Two-step login', Website.profile, help: 'In your profile'),
                  WebsiteRow('OAuth sign-in', Website.oauth),
                  WebsiteRow('Updates', Website.updates, help: 'Update Coolify itself'),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Coolify extends ConsumerWidget {
  const _Coolify();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(sessionProvider).value?.active;
    return AppSection(
      title: 'Coolify',
      padded: false,
      child: AsyncView(
        value: ref.watch(instanceStateProvider),
        loading: const SkeletonList(rows: 2),
        onRetry: () => ref.invalidate(instanceStateProvider),
        data: (state) => AppRows(
          children: [
            DetailRow('Version', state.version),
            DetailRow('Address', active?.baseUrl, copyable: true),
            DetailRow(
              'Health',
              null,
              child: state.healthy
                  ? StatusBadge.text('Healthy', Tone.success)
                  : StatusBadge.text('Reports a problem', Tone.error),
            ),
          ],
        ),
      ),
    );
  }
}
