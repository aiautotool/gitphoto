@TestOn('vm')
library;

import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/takeout_zip.dart';
import 'package:kct_vault/takeout.dart';

void main() {
  test(
    'ZIP streams only Google media, preserves date and removes temporary files',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      const path = 'Takeout/Google Photos/2020/photo.jpg';
      final archive = Archive()
        ..add(ArchiveFile.bytes(path, [1, 2, 3]))
        ..add(
          ArchiveFile.string(
            '$path.supplemental-metadata.json',
            '{"photoTakenTime":{"timestamp":"1609459200"}}',
          ),
        )
        ..add(ArchiveFile.bytes('Takeout/Google Photos/2020/movie.MOV', [4, 5]))
        ..add(
          ArchiveFile.string(
            'Takeout/Google Photos/2020/movie.MOV.json',
            '{"photoTakenTime":{"timestamp":"1609372800"}}',
          ),
        )
        ..add(ArchiveFile.bytes('Takeout/Drive/2020/private.jpg', [1]))
        ..add(ArchiveFile.bytes('Takeout/Google Photos/../../escape.jpg', [2]));
      final file = await File(
        '${dir.path}/test.zip',
      ).writeAsBytes(ZipEncoder().encode(archive));
      final seen = <String>[];
      await readTakeout(file.path, (m, n) async {
        expect(n, 2);
        expect(
          await File(m.path).readAsBytes(),
          m.type == 'image' ? [1, 2, 3] : [4, 5],
        );
        if (m.type == 'image') expect(m.created, '2021-01-01T00:00:00.000Z');
        seen.add(m.path);
      });
      expect(seen.length, 2);
      for (final p in seen) {
        expect(File(p).existsSync(), false);
      }
      final resumed = <String>[];
      await readTakeout(file.path, (m, n) async {
        resumed.add(m.name);
        expect(n, 2);
      }, skip: 1);
      expect(resumed, ['photo.jpg']);
      await expectLater(
        readTakeout(file.path, (m, n) async => fail('unexpected'), skip: 3),
        throwsFormatException,
      );
      await file.writeAsBytes([1, 2]);
      await expectLater(
        readTakeout(file.path, (m, n) async => fail('unexpected')),
        throwsFormatException,
      );
    },
  );
  test(
    'duplicate identification uses all content chunks and size, not name',
    () {
      final a = {
        'name': 'a',
        'size': 4,
        'parts': ['a', 'b'],
      };
      expect(signature(a), signature({...a, 'name': 'other'}));
      expect(
        signature(a),
        isNot(
          signature({
            ...a,
            'parts': ['a', 'c'],
          }),
        ),
      );
    },
  );
}
