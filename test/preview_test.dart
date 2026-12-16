@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kct_vault/backup.dart';
import 'package:kct_vault/github.dart';
import 'package:kct_vault/kcv.dart';
import 'package:kct_vault/preview_cache.dart';

void main() {
  test(
    'cold grid reads only catalog and thumbnail, warm grid uses encrypted cache',
    () async {
      final key = base64Url.encode(randomBytes(32));
      final plain = bytes(
        '{"v":1,"type":"image","files":[{"name":"private.jpg"}]}',
      );
      final id = fingerprint(key, 'manifest/${sha256.convert(plain)}');
      final thumb = bytes('thumbnail');
      final objects = {
        catalogPath(id): await Kcv(id, key).seal(plain),
        previewPath(id): await Kcv(
          fingerprint(key, 'preview/$id'),
          key,
        ).seal(thumb),
      };
      int requests = 0;
      final git = GitHub(
        'o/r',
        'fake',
        MockClient((r) async {
          expect(r.method, 'GET');
          expect(r.url.path, isNot(contains('/objects/')));
          requests++;
          return http.Response.bytes(
            objects[r.url.path.substring('/repos/o/r'.length)]!,
            200,
          );
        }),
      );
      final archive = Archive(git, key, () async => true, readOnly: true);
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      final cache = PreviewCache(dir, key);
      for (int i = 0; i < 2; i++) {
        expect(
          (await cache.loadMetadata(archive, id))['files'][0]['name'],
          'private.jpg',
        );
        expect(await cache.loadThumb(git, id), thumb);
        expect(requests, 2);
      }
      await cache.saveIndex([id]);
      expect(await cache.index(), [id]);
      expect(
        await PreviewCache(dir, base64Url.encode(randomBytes(32))).thumb(id),
        isNull,
      );
      await cache.file('t-$id.bin').writeAsBytes([0, 1, 2]);
      expect(await cache.loadThumb(git, id), thumb);
      expect(requests, 3);
    },
  );
  test('bounded parallel grid loads each item once', () async {
    int count = 0, max = 0;
    final done = <int>[];
    await parallelGrid(List.generate(26, (i) => i), (i) async {
      count++;
      if (count > max) {
        max = count;
      }
      await Future<void>.delayed(Duration.zero);
      done.add(i);
      count--;
    });
    expect(max, 4);
    expect(done.toSet().length, 26);
  });
}
