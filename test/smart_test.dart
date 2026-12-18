@TestOn('vm')
library;

import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kct_vault/backup.dart' hide matches;
import 'package:kct_vault/github.dart';
import 'package:kct_vault/kcv.dart';
import 'package:kct_vault/tags.dart';
import 'package:kct_vault/smart_store.dart';

void main() {
  test(
    'sealed original, preview and manifest expose no photo metadata',
    () async {
      final objects = <String, Uint8List>{};
      final key = base64Url.encode(randomBytes(32));
      final api = GitHub(
        'o/r',
        'test',
        MockClient((r) async {
          if (r.url.path == '/repos/o/r') {
            return http.Response(
              '{"id":7,"private":true,"visibility":"private","full_name":"o/r","size":1,"permissions":{"push":true,"pull":true}}',
              200,
            );
          }
          if (r.method == 'GET') {
            return http.Response.bytes(
              objects[r.url.path] ?? [],
              objects.containsKey(r.url.path) ? 200 : 404,
            );
          }
          expect(r.method, 'PUT');
          final body = jsonDecode(r.body);
          expect(body['message'], 'Add KCV object');
          final blob = base64Decode(body['content']);
          expect(blob.take(4), [75, 67, 86, 33]);
          for (final secret in [
            'private-sample.jpg',
            'GPS-12345',
            '2026-01-02',
            'secret-thumbnail',
            'private-image',
            'sensitive-exif',
          ]) {
            for (final part in [
              r.url.toString(),
              r.headers.toString(),
              r.body,
              utf8.decode(blob, allowMalformed: true),
            ]) {
              expect(part, isNot(contains(secret)));
            }
          }
          objects[r.url.path] = blob;
          return http.Response('{}', 201);
        }),
      );
      final vault = Archive(api, key, () async => true);
      final original = bytes('private-image sensitive-exif GPS-12345');
      final chunk = chunkId(key, original);
      await vault.put(chunk, api.path(chunk), original);
      final id = await vault.manifest({
        'v': 1,
        'type': 'image',
        'created': '2026-01-02',
        'files': [
          {
            'name': 'private-sample.jpg',
            'size': original.length,
            'parts': [chunk],
          },
        ],
      });
      await vault.put(
        fingerprint(key, 'preview/$id'),
        previewPath(id),
        bytes('secret-thumbnail'),
      );
      expect(objects.length, 3);
      expect(await decodePart(chunk, key, await api.download(chunk)), original);
      expect(
        (await vault.catalog(id))['files'][0]['name'],
        'private-sample.jpg',
      );
    },
  );
  test('metadata padding and AI_PENDING never erases confirmed labels', () {
    expect(recordBytes({'tag': 'mèo'}).length, 1024);
    expect(recordBytes({'tag': 'a longer private label'}).length, 1024);
    final labels = Labels()
      ..apply({
        'kind': 'ai',
        'model': 'v1',
        'state': 'AI_DONE',
        'scores': {'chó': 0.9},
      })
      ..apply({'kind': 'ai', 'model': '', 'state': 'AI_PENDING', 'scores': {}});
    expect(labels.tags, {'chó'});
  });

  test('VI/EN, diacritics, year, exclusion, confidence and feedback', () {
    final labels = Labels();
    final ai = {
      'kind': 'ai',
      'state': 'AI_DONE',
      'model': 'unit',
      'scores': classify({
        'beach': .9,
        'coffee': .8,
        'cat': .48,
        'dog': .3,
        'unknown-sensitive': .99,
      }),
    };
    labels.apply(ai);
    expect(labels.tags, containsAll(['biển', 'cà_phê', 'thiên_nhiên']));
    expect(labels.suggestions, contains('mèo'));
    expect(labels.scores.keys, isNot(contains('unknown-sensitive')));
    final index = searchText(
      'private.jpg',
      'image',
      DateTime(2025),
      labels.tags,
    );
    for (final q in [
      '#bien',
      'BEACH 2025',
      'cà phê',
      'ca phe',
      'coffee -video',
      'mèo | biển',
      'biển',
    ]) {
      expect(matchesQuery(index, q), true, reason: q);
    }
    expect(matchesQuery(index, 'biển 2023'), false);
    labels.apply({'kind': 'edit', 'tag': 'biển', 'yes': false});
    labels.apply(ai);
    expect(labels.tags, isNot(contains('biển')));
  });
  test(
    'private-only request boundary, sealed metadata, restore & tamper',
    () async {
      final key = base64Url.encode(randomBytes(32));
      final id = newId();
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      final source = SmartStore(key, await Directory('${dir.path}/a').create());
      final target = SmartStore(key, await Directory('${dir.path}/b').create());
      final remote = <String, Uint8List>{};
      final tree = <String, String>{};
      bool private = true;
      final git = GitHub(
        'o/r',
        'test',
        MockClient((r) async {
          if (r.url.path == '/repos/o/r') {
            return http.Response(
              jsonEncode({
                'id': 1,
                'private': private,
                'visibility': private ? 'private' : 'public',
                'full_name': 'o/r',
                'permissions': {'push': true, 'pull': true},
                'size': 0,
              }),
              200,
            );
          }
          final path = r.url.path.substring('/repos/o/r/contents/'.length);
          if (r.method == 'PUT') {
            expect(private, true);
            expect(
              path,
              matches(RegExp(r'^\.kcv/records/[0-9a-f]{2}/[0-9a-f]{32}\.kcv$')),
            );
            expect(path, isNot(contains(id)));
            final body = jsonDecode(r.body);
            expect(body.keys, unorderedEquals(['message', 'content']));
            expect(body['message'], 'Add KCV object');
            final blob = base64Decode(body['content']);
            for (final value in [
              id,
              'Đà Lạt',
              'secret_gps',
              'filter',
              'USER',
              'asset',
              'beach',
              'tag',
            ]) {
              expect(
                utf8.decode(blob, allowMalformed: true),
                isNot(contains(value)),
              );
            }
            remote[path] = blob;
            tree[path] = gitBlobSha(blob);
            return http.Response('{}', 201);
          }
          return remote[path] == null
              ? http.Response('', 404)
              : http.Response.bytes(remote[path]!, 200);
        }),
      );
      final vault = Archive(git, key, () async => true);
      await source.edit(id, 'secret_gps', true);
      await source.append(newId(), {
        'kind': 'rule',
        'title': 'Đà Lạt',
        'filter': 'beach 2025',
        'deleted': false,
      });
      await source.edit(id, 'secret_gps', false);
      await source.flush(vault);
      await source.flush(vault);
      expect(remote.length, 3);
      await target.pull(vault, tree);
      final restored = await target.events();
      expect(restored.length, 3);
      expect(restored.last['yes'], false);
      expect(restored[1]['title'], 'Đà Lạt');
      final name = remote.keys.first.split('/').last.split('.').first;
      final blob = remote.values.first;
      await expectLater(target.read(newId(), blob), throwsA(anything));
      blob[30] ^= 1;
      await expectLater(target.read(name, blob), throwsA(anything));
      private = false;
      await source.edit(id, 'new', true);
      await expectLater(source.flush(vault), throwsA(isA<GitFailure>()));
      expect(remote.length, 3);
    },
  );
  test('no raw filename in upload path and no vector in metadata', () async {
    final key = base64Url.encode(randomBytes(32));
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final db = SmartStore(key, dir);
    final git = GitHub(
      'o/r',
      'test',
      MockClient((_) async => fail('network access')),
    );
    await db.append(newId(), {
      'kind': 'ai',
      'embedding': [1, 2, 3],
    });
    await expectLater(
      db.flush(Archive(git, key, () async => true)),
      throwsFormatException,
    );
    final body = await SealedUpload.create(Kcv(newId(), key), bytes('photo'));
    await expectLater(
      git.request('/contents/personal.jpg', sealed: body),
      throwsFormatException,
    );
  });
}
