import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../resource_ref.dart';

/// Opens a shell in the containers of [resource].
void openConsole(BuildContext context, ResourceRef resource) {
  final server = resource.serverUuid;
  if (server == null) return toast(context, "Coolify hasn't said which server this is on. Try again in a moment.");
  context.push(Routes.console(server, of: resource.uuid, name: resource.name));
}

class ConsoleButton extends StatelessWidget {
  const ConsoleButton(this.resource, {super.key});
  final ResourceRef resource;

  @override
  Widget build(BuildContext context) =>
      AppIconButton(LucideIcons.squareTerminal, label: 'Console', onPressed: () => openConsole(context, resource));
}
