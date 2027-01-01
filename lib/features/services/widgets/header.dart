import 'package:flutter/widgets.dart';

import '../../../ui/ui.dart';
import '../data/service.dart';

/// The line under the title: the status, then the project and environment. When there is little room
/// the project is cut first, because production or staging is what you need to see before you stop something.
class ServiceStatusLine extends StatelessWidget {
  const ServiceStatusLine(this.status, this.place, {super.key});
  final ResourceStatus status;
  final ServicePlace? place;

  @override
  Widget build(BuildContext context) {
    final project = place?.project, environment = place?.environment;
    Widget text(String s) => Text(s, maxLines: 1, overflow: TextOverflow.ellipsis);
    return LayoutBuilder(
      builder: (_, box) => Row(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth * (environment == null ? 1 : 0.6)),
            child: StatusBadge(status, small: true),
          ),
          if (environment != null)
            Expanded(
              child: LayoutBuilder(
                builder: (_, rest) => Row(
                  children: [
                    Flexible(child: text('  ·  ${project ?? 'Project'}')),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: rest.maxWidth),
                      child: text(' / $environment'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
