import 'package:flutter/widgets.dart';

import '../../../ui/ui.dart';

@immutable
class Choice {
  const Choice(this.title, this.onTap, {this.help, this.icon, this.tag});
  final String title;
  final String? help;
  final IconData? icon;

  /// A short word after the name, for example `Private`.
  final String? tag;

  /// Null when it can't be chosen now.
  final VoidCallback? onTap;
}

/// Rows to pick one thing from, with a search box when there are many and [searchable] is true.
/// Shows only the first [_most], because a GitHub app can have thousands of repositories.
class ChoiceList extends StatefulWidget {
  const ChoiceList({
    super.key,
    required this.title,
    this.subtitle,
    required this.choices,
    this.hint = 'Search',
    this.searchable = true,
  });
  final String title;
  final String? subtitle;
  final List<Choice> choices;
  final String hint;
  final bool searchable;

  @override
  State<ChoiceList> createState() => _ChoiceListState();
}

class _ChoiceListState extends State<ChoiceList> {
  static const _most = 60;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    // So that `uptime-kuma` finds `Uptime Kuma`.
    String plain(String s) => s.trim().toLowerCase().replaceAll(RegExp('[-_]'), ' ');
    final q = plain(_query);
    final found = [
      for (final c in widget.choices)
        if (plain(c.title).contains(q)) c,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.searchable && widget.choices.length > 8) ...[
          SearchField(hint: widget.hint, onChanged: (v) => setState(() => _query = v)),
          const SizedBox(height: Gap.m),
        ],
        AppSection(
          title: widget.title,
          subtitle: widget.subtitle,
          padded: false,
          child: found.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(Gap.m),
                  child: Text('Nothing matches.', style: context.t.dim),
                )
              : AppRows(
                  children: [
                    for (final c in found.take(_most)) _row(c),
                    if (found.length > _most)
                      Padding(
                        padding: const EdgeInsets.all(Gap.m),
                        child: Text('${found.length - _most} more. Search to find them.', style: context.t.caption),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _row(Choice c) => Opacity(
    opacity: c.onTap == null ? 0.5 : 1,
    child: AppRow(
      title: c.title,
      leading: c.icon == null ? null : RowIcon(c.icon!),
      subtitle: c.help == null ? null : Text(c.help!),
      trailing: c.tag == null ? null : AppTag(c.tag!),
      onTap: c.onTap,
    ),
  );
}
