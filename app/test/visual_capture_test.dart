// Visual-capture harness for manual review: renders the real pages with the
// fixture data and the app's fonts, then writes PNGs to the directory in
// OC_CAPTURE_DIR. Skipped (no-op) when the variable isn't set, so it never runs
// in CI:
//
//   OC_CAPTURE_DIR=C:\shots flutter test test/visual_capture_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_campus/features/shell/app_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/page_fixtures.dart';

const _phone = Size(390, 844);
const _desktop = Size(1440, 900);

void main() {
  final dir = Platform.environment['OC_CAPTURE_DIR'];
  if (dir == null) return;

  setUpAll(loadAppFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> shot(WidgetTester tester, String name, Widget page, Size size,
      {bool dark = false, String? tab}) async {
    final key = GlobalKey();
    await pumpPage(tester, RepaintBoundary(key: key, child: page),
        size: size, dark: dark);
    await settle(tester);
    if (tab != null) {
      await tester.tap(find.byTooltip(tab).first);
      await settle(tester, 30);
    }
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      File('$dir/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  for (final MapEntry(key: name, value: page) in pages.entries) {
    testWidgets('capture $name', (tester) async {
      await shot(tester, '${name}_phone', page(), _phone);
      await shot(tester, '${name}_phone_dark', page(), _phone, dark: true);
      await shot(tester, '${name}_desktop', page(), _desktop);
    });
  }
  for (final tab in ['Academics', 'Finance', 'Services']) {
    testWidgets('capture tab $tab', (tester) async {
      final name = tab.toLowerCase();
      await shot(tester, '${name}_phone', const AppShell(), _phone, tab: tab);
      await shot(tester, '${name}_desktop', const AppShell(), _desktop,
          tab: tab);
    });
  }
}
