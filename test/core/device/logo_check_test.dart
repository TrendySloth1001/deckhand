import 'dart:convert';

import 'package:deckhand/core/device/logo_check.dart';
import 'package:deckhand/core/device/logos.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a logo that comes out empty or of one colour is passed over, and a white one is marked', (tester) async {
    Logo svg(String inside) => Logo(
      plainSvg(utf8.encode('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">$inside</svg>')),
      fills: false,
    );
    await tester.runAsync(() async {
      expect(await checkLogo(svg('<rect width="32" height="32" fill="#fff"/>')), null);
      expect(await checkLogo(svg('')), null);
      expect((await checkLogo(svg('<circle cx="16" cy="16" r="9" fill="#fff"/>')))!.pale, true);
      expect((await checkLogo(svg('<circle cx="16" cy="16" r="9" fill="#123"/>')))!.pale, false);
      // Only the white square would be left without the drawing inside the drawing.
      const nested =
          '<rect width="32" height="32" fill="#fff"/>'
          '<svg x="3" y="7" width="26" height="18" viewBox="32 30 104 62"><g fill="#0A0A0A"><rect x="64" y="34" width="40" height="40"/></g></svg>';
      expect((await checkLogo(svg(nested)))!.pale, false);
    });
  });
}
