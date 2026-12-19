@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/kcv.dart';
import 'package:kct_vault/memories/engine.dart';
import 'package:kct_vault/memories/database.dart';

void main() {
  final now = DateTime(2024, 2, 29, 14);
  final frames = List.generate(
    6,
    (i) => FrameInfo(
      'id$i',
      DateTime(2020, 2, 29, 12, i),
      tags: {'biển'},
      favorite: i == 1,
      hash: i < 2 ? 456 : 0,
    ),
  );
  test('leap day, idempotence and better burst frame', () {
    final a = compose(frames, now, MemoryRules());
    expect(a.first.kind, 'day');
    expect(a.first.ids, contains('id1'));
    expect(a.first.ids, isNot(contains('id0')));
    expect(
      compose(frames, now, MemoryRules()).map((e) => e.id),
      a.map((e) => e.id),
    );
    expect(
      compose(
        frames,
        DateTime(2023, 3, 1),
        MemoryRules(),
      ).any((e) => e.kind == 'day'),
      isFalse,
    );
    expect(compose(frames.take(2).toList(), now, MemoryRules()), isEmpty);
  });
  test('privacy before ranking', () {
    expect(compose(frames, now, MemoryRules(enabled: false)), isEmpty);
    expect(
      compose(
        frames,
        now,
        MemoryRules(
          ranges: [
            ['2020-02-28', '2020-03-01'],
          ],
        ),
      ),
      isEmpty,
    );
    expect(
      compose(frames, now, MemoryRules(hidden: {'a:id2'})).expand((e) => e.ids),
      isNot(contains('id2')),
    );
  });
  test('gradient detail scores higher than clipped blank', () {
    final pixels = Uint8List.fromList(
      List.generate(4096, (i) => (i ~/ 4) % 2 == 0 ? 60 : 210),
    );
    expect(
      inspectFrame(pixels).quality,
      greaterThan(inspectFrame(Uint8List(4096)).quality),
    );
  });
  test('encrypted migration, reopen and rollback', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/db');
    final key = base64Url.encode(randomBytes(32));
    var db = MemoryDb(key, NativeDatabase(file));
    await db.save('profile', {'title': 'never-plaintext'});
    await db.save('adaptive/v1', {
      'samples': [
        ['opaque', 'private-concept', true],
      ],
    });
    await expectLater(
      db.transaction(() async {
        await db.save('profile', {'title': 'changed'});
        throw const FormatException();
      }),
      throwsFormatException,
    );
    await db.close();
    expect(
      latin1.decode(await file.readAsBytes()),
      isNot(contains('never-plaintext')),
    );
    expect(
      latin1.decode(await file.readAsBytes()),
      isNot(contains('private-concept')),
    );
    db = MemoryDb(key, NativeDatabase(file));
    expect(
      (await db.getRecord('adaptive/v1'))!['samples'][0][1],
      'private-concept',
    );
    expect((await db.getRecord('profile'))!['title'], 'never-plaintext');
    await db.close();
  });
}
