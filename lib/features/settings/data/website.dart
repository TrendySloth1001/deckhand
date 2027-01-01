import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/auth/session.dart';
import '../../../ui/ui.dart';

/// Pages of Coolify's website for what its API can't do.
abstract final class Website {
  static const apiTokens = '/security/api-tokens',
      members = '/team/members',
      team = '/team',
      oauth = '/settings/oauth',
      updates = '/settings/updates',
      advanced = '/settings/advanced',
      profile = '/profile';
}

/// Opens a page of the Coolify in use in the phone's browser.
Future<void> openWebsite(BuildContext context, WidgetRef ref, String path) async {
  final active = ref.read(sessionProvider).value?.active;
  if (active != null) await openLink(context, Uri.parse('${active.baseUrl}$path'));
}

Future<void> openLink(BuildContext context, Uri address) => runAction(context, () async {
  if (!await launchUrl(address, mode: LaunchMode.externalApplication)) {
    throw const FormatException("Couldn't open the browser.");
  }
});
