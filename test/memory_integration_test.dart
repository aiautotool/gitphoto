@TestOn('vm')
library;

import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kct_vault/backup.dart' hide matches;
import 'package:kct_vault/github.dart';
import 'package:kct_vault/kcv.dart';
import 'package:kct_vault/memories/engine.dart';
import 'package:kct_vault/memories/transfer.dart';
import 'package:kct_vault/memories/reminders.dart';

void main() {
  test(
    'private sync: encrypted wire, idempotent retry, conflict and tamper',
    () async {
      final data = <String, Uint8List>{};
      var writes = 0;
      final client = MockClient((req) async {
        if (req.url.path == '/repos/o/r') {
          return http.Response(
            '{"id":2,"private":true,"visibility":"private","full_name":"o/r","permissions":{"push":true,"pull":true}}',
            200,
          );
        }
        expect(
          req.url.path,
          matches(
            r'^/repos/o/r/contents/\.kcv/memories/[a-f0-9]{2}/[a-f0-9]{32}\.kcv$',
          ),
        );
        if (req.method == 'PUT') {
          final payload = base64Decode(jsonDecode(req.body)['content']);
          for (final text in [
            'sensitive-title',
            'private-photo',
            '2026-12-19',
          ]) {
            expect(latin1.decode(payload), isNot(contains(text)));
            expect(req.body, isNot(contains(text)));
          }
          data[req.url.path] = payload;
          writes++;
          return http.Response('{}', 201);
        }
        return data.containsKey(req.url.path)
            ? http.Response.bytes(data[req.url.path]!, 200)
            : http.Response('', 404);
      });
      final key = base64Url.encode(randomBytes(32));
      final vault = Archive(
        GitHub('o/r', 'test', client),
        key,
        () async => true,
      );
      final p = {
        'v': 1,
        'title': 'sensitive-title',
        'ids': ['private-photo'],
        'date': '2026-12-19',
      };
      await writeRevision(vault, p);
      await writeRevision(vault, p);
      expect(writes, 1);
      final id = revision(key, p), blob = data.values.single;
      expect(await readRevision(vault, id, gitBlobSha(blob)), equals(p));
      await writeRevision(vault, {...p, 'title': 'other'});
      expect(writes, 2);
      blob.last ^= 1;
      await expectLater(
        readRevision(vault, id, gitBlobSha(blob)),
        throwsA(anything),
      );
    },
  );
  test('local clock respects quiet hours and year transition', () {
    expect(nextTime(DateTime(2026, 12, 31, 22), 9), DateTime(2027, 1, 1, 9));
    expect(() => nextTime(DateTime.now(), 20), throwsArgumentError);
  });
  test('excluded people and locations never enter event or recap', () {
    final photos = List.generate(
      9,
      (i) => FrameInfo(
        'p$i',
        DateTime(2024, 8, 14, 12, i),
        place: i < 3 ? '1,1' : '2,2',
        people: i < 6 ? {'hidden'} : {'allowed'},
        tags: {'biển'},
      ),
    );
    final output = compose(
      photos,
      DateTime(2026),
      MemoryRules(hidden: {'p:hidden', 'l:1,1'}),
      names: {'allowed': 'name'},
    );
    expect(output.any((s) => s.kind == 'person'), isTrue);
    expect(output.any((s) => s.kind == 'event'), isTrue);
    for (final s in output) {
      expect(s.ids, ['p6', 'p7', 'p8']);
    }
  });
}
