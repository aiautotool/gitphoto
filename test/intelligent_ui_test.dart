@TestOn('vm')
library;

import 'package:flutter/material.dart';
import 'package:kct_vault/memories/discovery.dart';
import 'package:kct_vault/dot/intent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/app/context_card.dart';
import 'package:kct_vault/app/navigation.dart';
import 'package:kct_vault/app/search_service.dart';
import 'package:kct_vault/design_system/vault_theme.dart';
import 'package:kct_vault/memories/engine.dart';

void main() {
  test('Vault duplicates require all ordered parts', () {
    Map file(List<String> ids) => {'size': 32, 'parts': ids};
    final a = file(['x', 'y']);
    expect(
      duplicateIds({
        'a': {
          'files': [a],
        },
        'b': {
          'files': [a],
        },
        'live': {
          'files': [
            a,
            file(['z']),
          ],
        },
        'c': {
          'files': [
            file(['y', 'x']),
          ],
        },
        'd': {'files': []},
      }),
      {'a', 'b'},
    );
    final q = SearchService('Ảnh trùng trong Vault');
    expect(
      q.matches(' a @p20251231 ', saved: true, classified: false),
      isFalse,
    );
    expect(
      q.matches(
        ' a @p20251231 ',
        saved: true,
        classified: false,
        duplicate: true,
      ),
      isTrue,
    );
  });

  test('Only registered Dot shortcuts are shown', () {
    expect(availableShortcuts(DateTime(2026, 12, 19)), hasLength(3));
  });
  test('Similar frames respect privacy and time limits', () {
    final now = DateTime(2026, 12, 19);
    final rows = discover((
      frames: [
        for (final i in [0, 1, 2, 35])
          FrameInfo('$i', now.add(Duration(minutes: i)), hash: 123456 + i),
      ],
      now: now.add(const Duration(hours: 1)),
      rules: MemoryRules(hidden: {'a:1'}),
    ));
    expect(
      rows.singleWhere((s) => s.kind == 'similar').ids,
      unorderedEquals(['0', '2']),
    );
  });

  test('Unseen memories are prioritized by context', () {
    const day = Story('d', 'day', 'D', ['a']),
        trip = Story('t', 'trip', 'T', ['b']);
    expect(highlight([trip, day], {}, {}), day);
    expect(highlight([trip, day], {'d'}, {}), trip);
    expect(highlight([trip, day], {'d', 't'}, {}), isNull);
  });
  test('Vietnamese time, media and backup filters compose', () {
    final last = SearchService('Tháng trước', clock: DateTime(2026, 1, 3));
    expect(last.text(' a @p20251231 '), isTrue);
    expect(last.text(' a @p20260101 '), isFalse);
    final video = SearchService('Video chưa sao lưu');
    expect(
      video.matches(' a @v20251231 ', saved: false, classified: true),
      isTrue,
    );
    expect(
      video.matches(' a @v20251231 ', saved: true, classified: true),
      isFalse,
    );
    expect(video.text(' a @p20251231 '), isFalse);
    expect(
      SearchService(
        'Ảnh chưa phân loại',
      ).matches(' a @p20251231 ', saved: true, classified: true),
      isFalse,
    );
  });
  for (final size in [
    const Size(320, 640),
    const Size(390, 844),
    const Size(820, 1180),
    const Size(844, 390),
  ]) {
    testWidgets('Navigation $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final mode in Brightness.values) {
        int tab = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: vaultTheme(mode),
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                disableAnimations: true,
                textScaler: TextScaler.linear(size.width == 320 ? 2 : 1),
              ),
              child: Scaffold(
                bottomNavigationBar: GlassNavigation(
                  current: 0,
                  select: (i) => tab = i,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (var i = 1; i < 5; i++) {
          await tester.tap(find.byIcon(sections[i].$2));
          await tester.pump();
          expect(tab, i);
        }
        expect(tester.takeException(), isNull);
      }
    });
  }
}
