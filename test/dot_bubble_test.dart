import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/dot/bubble.dart';

void main() {
  testWidgets(
    'Dot opens on tap, docks after drag and leaves gallery interactive',
    (tester) async {
      int opened = 0, taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps++,
                ),
                DotBubble(open: () => opened++),
              ],
            ),
          ),
        ),
      );
      final dot = find.text('Dot');
      await tester.tapAt(const Offset(200, 200));
      expect(taps, 1);
      await tester.tap(dot);
      expect(opened, 1);
      await tester.drag(dot, const Offset(-680, -230));
      await tester.pumpAndSettle();
      expect(tester.getCenter(dot).dx, lessThan(70));
      expect(opened, 1);
      await tester.tap(dot);
      expect(opened, 2);
    },
  );
}
