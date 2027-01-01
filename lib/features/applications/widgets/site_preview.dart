import 'package:flutter/material.dart';

import '../../../core/device/site_view.dart';
import '../../../ui/ui.dart';
import 'links.dart';

/// The website of an app in a small box, as it looks on a computer. Opens it in the browser.
class SitePreview extends StatefulWidget {
  const SitePreview(this.url, {super.key});
  final String url;

  @override
  State<SitePreview> createState() => _SitePreviewState();
}

class _SitePreviewState extends State<SitePreview> {
  bool? _shows;
  int _round = 0;

  @override
  void didUpdateWidget(SitePreview old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _shows = null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    // Coolify keeps http for websites behind a proxy, which have https to the outside.
    final page = Uri.parse(widget.url).replace(scheme: 'https');
    final radius = BorderRadius.circular(Gap.radiusCard + 4);
    return Container(
      decoration: BoxDecoration(color: c.card, borderRadius: radius),
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: c.cardBorder),
        borderRadius: radius,
      ),
      clipBehavior: Clip.antiAlias,
      child: AspectRatio(
        aspectRatio: 16 / 10,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_shows != false)
              SiteView(page, key: ValueKey((page, _round)), onState: (shows) => setState(() => _shows = shows)),
            // Covers the page while it is still being put together.
            IgnorePointer(
              child: AnimatedOpacity(
                opacity: _shows == true ? 0 : 1,
                duration: const Duration(milliseconds: 250),
                child: ColoredBox(
                  color: c.card,
                  child: Center(
                    child: _shows == false
                        ? Text("The preview can't be loaded", style: context.t.dim)
                        : SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: c.fgFaint),
                          ),
                  ),
                ),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: Semantics(
                container: true,
                button: true,
                label: 'Preview of ${page.host}. Opens the website.',
                child: InkWell(onTap: () => openLink(context, widget.url)),
              ),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: _Reload(() {
                setState(() {
                  _shows = null;
                  _round++;
                });
              }),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small to look at, so that it hides little of the page, with a full-size area to hit.
class _Reload extends StatelessWidget {
  const _Reload(this.onTap);
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      container: true,
      button: true,
      label: 'Load the preview again',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.square(
          dimension: Gap.touch,
          child: Center(
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: c.card.withValues(alpha: 0.9),
                border: Border.all(color: c.cardBorder),
                shape: BoxShape.circle,
              ),
              child: Icon(LucideIcons.refreshCw, size: 13, color: c.fgDim),
            ),
          ),
        ),
      ),
    );
  }
}
