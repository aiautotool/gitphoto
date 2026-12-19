@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kct_vault/account.dart';
import 'package:kct_vault/backup.dart';
import 'package:kct_vault/github.dart';
import 'package:kct_vault/kcv.dart';

void main() {
  test('video chunks are strictly below 500 MB including encryption', () {
    for (final n in [
      1,
      limit - 1,
      limit,
      limit + 1,
      499999999,
      500000000,
      500000001,
      1000000001,
      1073741825,
      4294967297,
    ]) {
      expect(exceedsUploadLimit(n, video: true), false);
      final count = partCount(n);
      int sum = 0;
      for (int i = 0; i < count; i++) {
        final bytes = partSize(n, i);
        expect(bytes + 44, lessThan(500000000));
        expect(bytes, greaterThan(0));
        sum += bytes;
      }
      expect(sum, n);
    }
    expect(partCount(500000001), 60);
    expect(() => partCount(0), throwsFormatException);
    expect(() => partCount(maxVideoBytes + 1), throwsFormatException);
  });
  test('1 GB per still image, independent of total repository bytes', () async {
    expect(exceedsUploadLimit(1000000000), isFalse);
    expect(exceedsUploadLimit(1000000001), isTrue);
    expect(maxRestoreBytes, greaterThanOrEqualTo(1073741824));
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final oversized = File('${dir.path}/large.jpg');
    final handle = await oversized.open(mode: FileMode.write);
    await handle.truncate(1000000001);
    await handle.close();
    final git = GitHub(
      'o/r',
      'test',
      MockClient((_) async => fail('no network expected')),
    );
    final vault = Archive(
      git,
      base64Url.encode(randomBytes(32)),
      () async => true,
    );
    await expectLater(
      vault.resource(oversized, 'large.jpg'),
      throwsA(
        isA<FileSystemException>().having(
          (e) => e.message,
          'limit',
          'over-limit',
        ),
      ),
    );
  });

  test('cloud catalog ignores unrelated files and malformed paths', () {
    const id = 'ab000000000000000000000000000000';
    expect(
      catalogIds({
        '.kcv/catalog/ab/$id.kcv': 'a',
        '.kcv/catalog/ac/$id.kcv': 'b',
        'objects/ab/$id.kcv': 'c',
        '.kcv/catalog/ab/file.kcv': 'd',
      }),
      [id],
    );
    expect(
      gitBlobSha(bytes('hello\n')),
      'ce013625030ba8dba906f756967f9e9ca394464a',
    );
  });
  test('cleanup requires unchanged verified blobs and complete tree', () async {
    var truncated = false;
    var sha = gitBlobSha(bytes('original'));
    final git = GitHub(
      'o/r',
      'test',
      MockClient((r) async {
        expect(r.method, 'GET');
        if (r.url.path.endsWith('/git/trees/HEAD')) {
          expect(r.url.queryParameters['recursive'], '1');
          return http.Response(
            jsonEncode({
              'truncated': truncated,
              'tree': [
                {
                  'type': 'blob',
                  'mode': '100644',
                  'path': 'objects/test',
                  'sha': sha,
                },
              ],
            }),
            200,
          );
        }
        return http.Response(
          '{"id":99,"private":true,"visibility":"private","full_name":"o/r","permissions":{"pull":true}}',
          200,
        );
      }),
    );
    final vault = Archive(
      git,
      base64Url.encode(randomBytes(32)),
      () async => true,
      readOnly: true,
    );
    vault.snapshot = await git.tree();
    await expectLater(vault.confirmSnapshot(), throwsA(isA<GitFailure>()));
    expect(
      () => vault.confirmBlob('/contents/objects/test', bytes('changed')),
      throwsA(isA<GitFailure>()),
    );
    vault.confirmBlob('/contents/objects/test', bytes('original'));
    await vault.confirmSnapshot();
    sha = 'modified';
    await expectLater(vault.confirmSnapshot(), throwsA(isA<GitFailure>()));
    truncated = true;
    await expectLater(git.tree(), throwsA(isA<GitFailure>()));
  });

  test('resume device grant after network interruption', () async {
    int calls = 0, retries = 0;
    final api = AccountApi(
      MockClient((req) async {
        if (++calls == 1) {
          throw http.ClientException('interrupted');
        }
        if (calls == 2) {
          return http.Response('{"error":"authorization_pending"}', 200);
        }
        return http.Response('{"access_token":"ok"}', 200);
      }),
    );
    final result = await api.poll(
      {
        'device_code': 'test',
        'interval': 0,
        'deadline': DateTime.now().millisecondsSinceEpoch + 10000,
      },
      () => true,
      foreground: () => true,
      reconnect: () => retries++,
    );
    expect(result['access_token'], 'ok');
    expect(retries, 1);
  });
  test('expired stored device code makes no request', () async {
    final api = AccountApi(MockClient((_) async => fail('expired grant')));
    await expectLater(
      api.poll({'device_code': 'test', 'deadline': 1}, () => true),
      throwsA(isA<GitFailure>()),
    );
  });

  test('private writable repositories only and private creation', () async {
    final api = AccountApi(
      MockClient((r) async {
        expect(r.url.host, 'api.github.com');
        if (r.method == 'GET') {
          return http.Response(
            '[{"private":true,"visibility":"private","permissions":{"push":true},"full_name":"o/p"},{"private":false,"visibility":"public","permissions":{"push":true},"full_name":"o/x"}]',
            200,
          );
        }
        expect(jsonDecode(r.body)['private'], true);
        return http.Response(
          '{"private":true,"visibility":"private","full_name":"o/p"}',
          201,
        );
      }),
    );
    expect(await api.repos('test'), ['o/p']);
    expect(await api.create('test', 'p'), 'o/p');
  });
  test('device grant without client secret', () async {
    final api = AccountApi(
      MockClient((r) async {
        expect(r.url.host, 'github.com');
        expect(r.body.contains('client_secret'), false);
        return http.Response(
          r.url.path.endsWith('/code')
              ? '{"interval":0,"expires_in":30,"device_code":"device"}'
              : '{"access_token":"test"}',
          200,
        );
      }),
    );
    expect(
      (await api.poll(await api.start(), () => true))['access_token'],
      'test',
    );
  });
  test('encrypted multi-part backup, retry, wrong key and pause', () async {
    final files = <String, List<int>>{};
    int writes = 0;
    final git = GitHub(
      'o/r',
      'test',
      MockClient((r) async {
        final path = r.url.path;
        if (path == '/repos/o/r') {
          return http.Response(
            '{"id":123,"size":2097152,"private":true,"visibility":"private","full_name":"o/r","permissions":{"push":true,"pull":true}}',
            200,
          );
        }
        if (r.method == 'PUT') {
          writes++;
          files[path] = base64Decode(jsonDecode(r.body)['content']);
          return http.Response('{}', 201);
        }
        return files.containsKey(path)
            ? http.Response.bytes(files[path]!, 200)
            : http.Response('', 404);
      }),
    );
    var enabled = true;
    final key = base64Url.encode(randomBytes(32));
    final archive = Archive(git, key, () async => enabled);
    await archive.verifyRoot(create: true);
    expect(archive.used, greaterThan(maxUploadBytes));
    await expectLater(
      Archive(
        git,
        base64Url.encode(randomBytes(32)),
        () async => true,
      ).verifyRoot(),
      throwsA(isA<GitFailure>()),
    );
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final source = await File(
      '${dir.path}/test',
    ).writeAsBytes(List.filled(limit + 1, 12));
    for (int i = 0; i < 2; i++) {
      final m = await archive.resource(source, 'private.mov');
      expect(m['parts'].length, 2);
      await archive.manifest(m);
      expect(writes, 4);
    }
    final reader = Archive(git, key, () async => enabled, readOnly: true);
    await reader.verifyRoot();
    final resource = await reader.resource(source, 'private.mov');
    final metadata = {
      'v': 1,
      'type': 'video',
      'files': [resource],
    };
    await expectLater(reader.manifest(metadata), throwsA(isA<GitFailure>()));
    expect(writes, 4);
    final mid = await archive.manifest(metadata);
    expect(await reader.manifest(metadata), mid);
    expect(await reader.audit(mid), limit + 1);
    final catalog = await reader.catalog(mid);
    final out = File('${dir.path}/restored.mov');
    final received = <int>[];
    await reader.restoreFile(
      catalog['files'].first,
      out,
      video: true,
      onProgress: (n, total) {
        expect(total, limit + 1);
        received.add(n);
      },
    );
    expect(received, [limit, limit + 1]);
    expect(await out.length(), limit + 1);
    expect((await out.readAsBytes()).every((b) => b == 12), isTrue);
    final last = '/repos/o/r${git.path(resource['parts'].last)}';
    final lost = files.remove(last)!;
    await expectLater(reader.audit(mid), throwsA(isA<GitFailure>()));
    await expectLater(
      reader.resource(source, 'private.mov'),
      throwsA(isA<GitFailure>()),
    );
    await expectLater(
      reader.restoreFile(resource, out),
      throwsA(isA<GitFailure>()),
    );
    expect(await out.length(), limit + 1);
    expect(dir.listSync().where((f) => f.path.endsWith('.partial')), isEmpty);
    files[last] = lost;
    lost[30] ^= 1;
    await expectLater(reader.audit(mid), throwsA(anything));
    await expectLater(
      reader.resource(source, 'private.mov'),
      throwsA(anything),
    );
    lost[30] ^= 1;
    await source.writeAsBytes([32]);
    await expectLater(
      reader.resource(source, 'private.mov'),
      throwsA(isA<GitFailure>()),
    );
    expect(writes, 5);
    enabled = false;
    await expectLater(
      archive.resource(source, 'private.mov'),
      throwsA(isA<GitFailure>()),
    );
    expect(files.keys.join(), isNot(contains('private.mov')));
  });
}
