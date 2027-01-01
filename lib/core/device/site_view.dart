import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'phone_channel.dart';

/// Stands in for the phone's web view, which tests and a computer don't have.
@visibleForTesting
Widget Function(Uri page)? debugSiteView;

bool get canShowSites => debugSiteView != null || hasPhoneChannel;

/// Whether the page at [next] may replace [home] in a view of it: only another page of the same website.
@visibleForTesting
bool staysOnSite(Uri home, Uri next) {
  String bare(Uri u) => u.host.toLowerCase().replaceFirst('www.', '');
  return next.scheme == 'https' && bare(next) == bare(home) && next.port == home.port;
}

/// Forgets cookies and files of the websites that were shown.
Future<void> clearSiteViews() async {
  if (!hasPhoneChannel) return;
  try {
    await WebViewCookieManager().clearCookies();
    final c = WebViewController();
    await c.clearCache();
    await c.clearLocalStorage();
  } catch (_) {
    // There was nothing, or the phone has no web view.
  }
}

/// A live website as it looks on a computer, [layoutWidth] wide and shrunk to fit. Only to look at: it can't be
/// touched, can't leave its website, and never gets anything from this app.
class SiteView extends StatefulWidget {
  const SiteView(this.page, {super.key, required this.onState, this.layoutWidth = 1280});
  final Uri page;
  final int layoutWidth;

  /// Called with true once the page shows, and with false when it can't be loaded.
  final ValueChanged<bool> onState;

  @override
  State<SiteView> createState() => _SiteViewState();
}

class _SiteViewState extends State<SiteView> {
  WebViewController? _view;
  bool _failed = false;
  double _shown = 360;

  @override
  void initState() {
    super.initState();
    if (debugSiteView != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _say(true));
    } else {
      _open();
    }
  }

  void _say(bool shows) {
    if (mounted) widget.onState(shows);
  }

  Future<void> _open() async {
    try {
      final view = WebViewController();
      await view.setJavaScriptMode(JavaScriptMode.unrestricted);
      // Nobody can answer a question in a picture.
      await view.setOnJavaScriptAlertDialog((_) async {});
      await view.setOnJavaScriptConfirmDialog((_) async => false);
      await view.setOnJavaScriptTextInputDialog((_) async => '');
      await view.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) => !r.isMainFrame || staysOnSite(widget.page, Uri.parse(r.url))
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onPageFinished: (_) => _shrink(view),
          onWebResourceError: (e) {
            if (e.isForMainFrame ?? false) _fail();
          },
        ),
      );
      if (!mounted) return;
      setState(() => _view = view);
      await view.loadRequest(widget.page);
    } catch (_) {
      _fail();
    }
  }

  void _fail() {
    _failed = true;
    _say(false);
  }

  /// Pages made for phones lay themselves out for the width of the view. This asks for the width of a computer.
  /// Twice, because some pages put their own tag back while they start.
  Future<void> _shrink(WebViewController view) async {
    for (final wait in const [500, 700]) {
      try {
        await view.runJavaScript(_wide(widget.layoutWidth, _shown));
      } catch (_) {
        // Then it shows as it does on a phone.
      }
      await Future<void>.delayed(Duration(milliseconds: wait));
      if (!mounted) return;
    }
    if (!_failed) _say(true);
  }

  static String _wide(int width, double shown) =>
      '''
(() => {
  for (const m of document.querySelectorAll('meta[name=viewport]')) m.remove();
  const m = document.createElement('meta');
  const s = $shown / $width;
  m.name = 'viewport';
  m.content = 'width=$width, initial-scale=' + s + ', minimum-scale=' + s + ', maximum-scale=' + s;
  document.head.appendChild(m);
  const c = document.createElement('style');
  c.textContent = '::-webkit-scrollbar{display:none}';
  document.head.appendChild(c);
})();''';

  @override
  Widget build(BuildContext context) => debugSiteView != null
      ? debugSiteView!(widget.page)
      : _view == null
      ? const SizedBox.expand()
      : LayoutBuilder(
          builder: (context, box) {
            _shown = box.maxWidth;
            return IgnorePointer(child: WebViewWidget(controller: _view!));
          },
        );
}
