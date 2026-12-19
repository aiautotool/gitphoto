@TestOn('vm')
library;

import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kct_vault/backup.dart';
import 'package:kct_vault/github.dart';
import 'package:kct_vault/kcv.dart';
import 'package:kct_vault/security/key_ring.dart';
import 'package:kct_vault/security/center.dart';
import 'package:kct_vault/migration/repository.dart';
import 'package:kct_vault/identity/mapping.dart';

void main() {
  final key = base64Url.encode(List.filled(32, 7));
  final v2 = 'v2:$key:${freshKey()}';
  const id = '000102030405060708090a0b0c0d0e0f';
  test(
    'V1 Node fixture, envelope rotation and authenticated context',
    () async {
      final codec = Kcv(id, v2);
      final legacy = base64Decode(
        'S0NWIQEBAAEAAAAAAAAABQMDAwMDAwMDAwMDA2niuhbqofS9+eU364E2APnw9sFe6A==',
      );
      final a = await codec.rotateDataKey(legacy),
          b = await codec.rotateDataKey(a);
      expect(utf8.decode(await codec.open(legacy)), 'hello');
      expect(utf8.decode(await Kcv(id, v2).open(b)), 'hello');
      expect(ByteData.sublistView(b).getUint32(8), 2);
      await expectLater(Kcv(id, key).open(b), throwsA(anything));
      expect(a.length, 5 + envelopeOverhead);
      for (final i in [0, 4, 8, 16, 60, 76, b.length - 1]) {
        final broken = Uint8List.fromList(b);
        broken[i] ^= 1;
        await expectLater(codec.open(broken), throwsA(anything));
      }
      await expectLater(Kcv(newId(), key).open(b), throwsA(anything));
      await expectLater(Kcv(id, freshKey()).open(b), throwsA(anything));
    },
  );
  test(
    'Password, recovery and device slots, crash on both sides of commit',
    () async {
      final recovery = freshKey();
      const old = 'first test password', next = 'second test password';
      final ring = await KeyRing.create(key, old, recovery);
      final master = await ring.withRecovery(recovery);
      expect(await ring.withPassword(old), master);
      final changed = await ring.changePassword(master, next);
      await expectLater(changed.withPassword(old), throwsA(anything));
      expect(await changed.withPassword(next), master);
      final replacement = freshKey();
      final rotated = await changed.changeRecovery(master, replacement);
      await expectLater(rotated.withRecovery(recovery), throwsA(anything));
      final file = await rotated.backup(master);
      final (restored, opened) = await KeyRing.restore(
        file,
        replacement,
        recovery: true,
      );
      expect(await restored.dataKey(opened), key);
      final bad = jsonDecode(utf8.decode(base64Url.decode(file)));
      bad[0] = ring.portable;
      await expectLater(
        KeyRing.restore(
          base64Url.encode(utf8.encode(jsonEncode(bad))),
          recovery,
          recovery: true,
        ),
        throwsA(anything),
      );
      final memory = {'key.7': key};
      var fault = 'key.7';
      final j = KeyJournal(
        (k) async => memory[k],
        (k, v) async {
          if (fault == k) throw StateError('interrupt');
          memory[k] = v;
        },
        (k) async {
          if (fault == k) throw StateError('interrupt');
          memory.remove(k);
        },
      );
      await expectLater(
        j.activate(7, key, ring, master, key),
        throwsStateError,
      );
      expect(await j.load(7), key);
      fault = 'pending.v2.7.remove';
      await j.activate(7, key, rotated, master, key);
      expect(await j.load(7), await rotated.runtimeKey(master));
      final newer = await KeyRing.create(
        await rotated.runtimeKey(master),
        next,
        replacement,
        previous: rotated,
      );
      final m2 = await newer.withRecovery(replacement);
      expect(newer.vault, ring.vault);
      expect(newer.version, 2);
      expect(m2, isNot(master));
      final crash = KeyJournal(
        j.read,
        j.write,
        (_) async => throw StateError('after commit'),
      );
      await expectLater(
        crash.activate(7, memory['key.7'], newer, m2, key),
        throwsStateError,
      );
      expect(await j.load(7), await rotated.runtimeKey(master));
      await expectLater(
        KeyRing.unlock(memory['key.7']!, 8, memory['device.v2.7']!),
        throwsA(anything),
      );
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
  test('Issuer and subject binding rejects substituted identities', () {
    expect(
      () => LinkedGoogleAccount.verified('123', {
        'sub': '456',
        'email_verified': true,
      }),
      throwsStateError,
    );
    expect(
      () => LinkedGoogleAccount.decode(
        '{"version":3,"iss":"other","sub":"123","email":"a"}',
      ),
      throwsFormatException,
    );
  });
  testWidgets(
    'Security center is reachable without Google or a selected vault',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: SecurityCenter()));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Trung tâm bảo mật'), findsOneWidget);
      expect(find.text('Đổi mật khẩu Vault'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  test('Only the first V2 content key can upgrade a legacy repository', () async {
    final files = <String, Uint8List>{
      '/repos/o/a/contents/.kcv/root.kcv': await Kcv(
        rootId,
        key,
      ).seal(bytes('KCT Vault 1/1')),
    };
    final git = GitHub(
      'o/a',
      'test',
      MockClient((r) async {
        final path = r.url.path;
        if (path == '/repos/o/a') {
          return http.Response(
            '{"id":1,"private":true,"visibility":"private","full_name":"o/a","permissions":{"pull":true,"push":true}}',
            200,
          );
        }
        if (r.method == 'PUT') {
          expect(files.containsKey(path), isFalse);
          files[path] = base64Decode(jsonDecode(r.body)['content']);
          return http.Response('', 201);
        }
        return files[path] == null
            ? http.Response('', 404)
            : http.Response.bytes(files[path]!, 200);
      }),
    );
    await Archive(git, v2, () async => true).verifyRoot();
    expect(files.length, 2);
    await Archive(git, v2, () async => true, readOnly: true).verifyRoot();
    for (final wrong in [key, 'v2:$key:${freshKey()}']) {
      await expectLater(
        Archive(git, wrong, () async => true).verifyRoot(),
        throwsA(isA<GitFailure>()),
      );
    }
    expect(files.length, 2);
  });
  for (final renew in [false, true]) {
    test(
      'Repository copy resumes and authenticates destination, renew=$renew',
      () async {
        final src = <String, Uint8List>{}, dst = <String, Uint8List>{};
        var interrupted = false;
        final httpClient = MockClient((r) async {
          final repo = r.url.pathSegments[2], files = repo == 'a' ? src : dst;
          final p = r.url.pathSegments.skip(3).join('/');
          if (p.isEmpty) {
            return http.Response(
              jsonEncode({
                'id': repo == 'a' ? 1 : 2,
                'full_name': 'o/$repo',
                'private': true,
                'visibility': 'private',
                'permissions': {'pull': true, 'push': true},
              }),
              200,
            );
          }
          if (p == 'git/trees/HEAD') {
            return http.Response(
              jsonEncode({
                'truncated': false,
                'tree': [
                  for (final e in files.entries)
                    {
                      'path': e.key,
                      'sha': gitBlobSha(e.value),
                      'mode': '100644',
                      'type': 'blob',
                    },
                ],
              }),
              200,
            );
          }
          final name = p.substring('contents/'.length);
          if (r.method == 'PUT') {
            expect(repo, 'b');
            expect(files.containsKey(name), isFalse);
            files[name] = base64Decode(jsonDecode(r.body)['content']);
            if (!interrupted) {
              interrupted = true;
              throw StateError('offline');
            }
            return http.Response('', 201);
          }
          return files[name] == null
              ? http.Response('', 404)
              : http.Response.bytes(files[name]!, 200);
        });
        final a = GitHub('o/a', 'test', httpClient),
            b = GitHub('o/b', 'test', httpClient);
        src['.kcv/root.kcv'] = await Kcv(
          rootId,
          key,
        ).seal(bytes('KCT Vault 1/1'));
        src['objects/00/$id.kcv'] = await Kcv(id, key).seal(bytes('test data'));
        src['.kcv/records/00/$id.kcv'] = await Kcv(
          recordKey(key, id),
          key,
        ).seal(bytes('private'));
        final source = Archive(a, v2, () async => true, readOnly: true);
        String? checkpoint;
        final job = RepositoryMigration(source, b, () async => checkpoint, (
          s,
        ) async {
          checkpoint = s;
        }, renew: renew);
        await expectLater(job.run((_, _) {}), throwsStateError);
        expect(dst.containsKey('.kcv/root.kcv'), isFalse);
        await job.run((_, _) {});
        expect(jsonDecode(checkpoint!)['verified'], true);
        expect(dst.length, src.length);
        expect(dst['objects/00/$id.kcv']![4], renew ? 2 : 1);
        await source.verifyRoot();
        await Archive(b, v2, () async => true, readOnly: true).verifyRoot();
        dst['objects/00/$id.kcv']![20] ^= 1;
        await expectLater(job.run((_, _) {}), throwsA(anything));
      },
    );
  }
}
