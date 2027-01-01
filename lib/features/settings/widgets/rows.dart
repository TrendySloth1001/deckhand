import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/ui.dart';
import '../data/website.dart';

/// A row that opens a page of Coolify's website.
class WebsiteRow extends ConsumerWidget {
  const WebsiteRow(this.title, this.path, {super.key, this.help});
  final String title;
  final String path;
  final String? help;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Semantics(
    link: true,
    child: AppRow(
      title: title,
      subtitle: help == null ? null : Text(help!),
      trailing: Icon(LucideIcons.externalLink, size: 15, color: context.c.fgFaint, semanticLabel: 'Opens the website'),
      chevron: false,
      onTap: () => openWebsite(context, ref, path),
    ),
  );
}

/// One of several choices, of which one is on.
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({super.key, required this.title, this.help, required this.selected, required this.onTap});
  final String title;
  final String? help;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: AppRow(
      title: title,
      subtitle: help == null ? null : Text(help!),
      trailing: selected ? Icon(LucideIcons.check, size: 16, color: context.c.accentText) : null,
      chevron: false,
      onTap: onTap,
    ),
  );
}

/// Short paragraphs under each other.
class Lines extends StatelessWidget {
  const Lines(this.texts, {super.key});
  final List<String> texts;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (i, text) in texts.indexed)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : Gap.s),
          child: Text(text, style: context.t.dim),
        ),
    ],
  );
}
