import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/album_card.dart';
import 'package:kct_vault/tags.dart';

void main() {
  test(
    'saved album scopes include both days, live photos and every OR term',
    () {
      final q = scopedQuery(
        'biển | mèo',
        'p',
        DateTime(2024, 6),
        DateTime(2024, 6, 30),
      );
      final match = compileQuery(q);
      String row(int day, String kind, String tag) =>
          searchText('IMG.jpg', kind, DateTime(2024, 6, day, 23, 59), [tag]);
      expect(match(row(1, 'live', 'biển')), isTrue);
      expect(match(row(30, 'image', 'mèo')), isTrue);
      expect(match(row(31, 'image', 'mèo')), isFalse);
      expect(match(row(0, 'image', 'biển')), isFalse);
      expect(match(row(1, 'video', 'mèo')), isFalse);
      expect(match(row(1, 'image', 'hoa')), isFalse);
      expect(
        compileQuery(scopedQuery('', 'v', null, null))(row(1, 'video', 'hoa')),
        isTrue,
      );
      expect(queryScope('@p20240630-20240601'), isNull);
      expect(queryScope('@a20240231-20240601'), isNull);
    },
  );
  testWidgets('narrow album card shows count and opens on tap', (tester) async {
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 136,
            height: 198,
            child: AlbumCard(
              title: 'Album du lịch của gia đình',
              count: const Text('1.248 mục'),
              cover: const ColoredBox(color: Colors.teal),
              open: () => opened = true,
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('1.248 mục'));
    expect(opened, isTrue);
  });
}
