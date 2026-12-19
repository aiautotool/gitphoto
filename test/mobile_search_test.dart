@TestOn('vm')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/smart_screen.dart';

void main() {
  testWidgets('compact search, history and album navigation', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: SmartScreen(showBackup: () {})));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Tìm ảnh'), findsOneWidget);
    await tester.tap(find.text('Video'));
    await tester.enterText(find.byType(TextField), 'Biển Đà Nẵng');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Tìm kiếm gần đây'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Xóa tất cả'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Tìm kiếm gần đây'), findsNothing);
    await tester.tap(find.byTooltip('Album thông minh'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Album thông minh'), findsOneWidget);
  });
}
