@TestOn('vm')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/gallery.dart';
import 'package:kct_vault/app/navigation.dart';
import 'package:kct_vault/design_system/vault_theme.dart';

void main() {
  testWidgets('Library tabs stay reachable without a media provider', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: vaultTheme(Brightness.dark),
        home: Library(vault: (_) => const SizedBox()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    for (final i in [1, 2, 3, 4, 0]) {
      await tester.tap(
        find.descendant(
          of: find.byType(GlassNavigation),
          matching: find.byIcon(sections[i].$2),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        tester.widget<GlassNavigation>(find.byType(GlassNavigation)).current,
        i,
      );
    }
    await tester.pumpWidget(const SizedBox());
  });
}
