import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kct_vault/kcv.dart';
import 'package:kct_vault/github.dart';

void main() {
  const id = '000102030405060708090a0b0c0d0e0f';
  final key = base64Url.encode(List.filled(32, 7));
  final codec = Kcv(id, key);
  final fixture = base64Decode(
    'S0NWIQEBAAEAAAAAAAAABQMDAwMDAwMDAwMDA2niuhbqofS9+eU364E2APnw9sFe6A==',
  );
  test('Node AES-GCM vector', () async {
    expect(utf8.decode(await codec.open(fixture)), 'hello');
  });
  test('reject corruption, truncation, wrong id and key', () async {
    for (final i in [0, 4, 5, 6, 7, 8, 15, 16, 28, 48]) {
      final b = Uint8List.fromList(fixture);
      b[i] ^= 1;
      await expectLater(codec.open(b), throwsA(anything));
    }
    await expectLater(codec.open(fixture.sublist(1)), throwsA(anything));
    await expectLater(Kcv(newId(), key).open(fixture), throwsA(anything));
    await expectLater(
      Kcv(id, base64Url.encode(randomBytes(32))).open(fixture),
      throwsA(anything),
    );
  });
  test('round trip and nonce', () async {
    final data = Uint8List(1024 * 1024);
    final a = await codec.seal(data);
    expect(a.length, data.length + 44);
    expect(a.sublist(16, 28), isNot((await codec.seal(data)).sublist(16, 28)));
    expect(await codec.open(a), data);
  });
  test('private to public stops write', () async {
    int calls = 0;
    final api = GitHub(
      'o/r',
      'test',
      MockClient((r) async {
        expect(r.method, 'GET');
        return http.Response(
          jsonEncode({
            'private': calls++ == 0,
            'visibility': 'private',
            'full_name': 'o/r',
            'permissions': {'push': true},
          }),
          200,
        );
      }),
    );
    await api.check(true);
    await expectLater(
      api.upload(
        id,
        await SealedUpload.create(
          codec,
          Uint8List.fromList(utf8.encode('hello')),
        ),
      ),
      throwsA(isA<GitFailure>()),
    );
    expect(calls, 2);
  });
  test('create only then raw read', () async {
    final api = GitHub(
      'o/r',
      'test',
      MockClient((r) async {
        if (r.url.path.endsWith('/o/r')) {
          return http.Response(
            '{"private":true,"visibility":"private","full_name":"o/r","permissions":{"push":true,"pull":true}}',
            200,
          );
        }
        expect(r.url.path, endsWith('/00/$id.kcv'));
        if (r.method == 'PUT') {
          final body = jsonDecode(r.body);
          expect(body['sha'], isNull);
          expect(
            utf8.decode(await codec.open(base64Decode(body['content']))),
            'hello',
          );
          return http.Response('{}', 201);
        }
        expect(r.headers['Accept'], contains('raw'));
        return http.Response.bytes(fixture, 200);
      }),
    );
    await api.upload(
      id,
      await SealedUpload.create(
        codec,
        Uint8List.fromList(utf8.encode('hello')),
      ),
    );
    expect(await api.download(id), fixture);
  });

  for (final status in [301, 401, 403, 404, 409, 429, 500]) {
    test('HTTP $status stops before writing', () async {
      final api = GitHub(
        'o/r',
        'test',
        MockClient((r) async {
          expect(r.method, 'GET');
          return http.Response('', status);
        }),
      );
      await expectLater(
        api.upload(
          id,
          await SealedUpload.create(
            codec,
            Uint8List.fromList(utf8.encode('hello')),
          ),
        ),
        throwsA(isA<GitFailure>()),
      );
    });
  }
  test('reject empty, oversized and trailing bytes', () async {
    await expectLater(codec.seal(Uint8List(0)), throwsFormatException);
    await expectLater(codec.seal(Uint8List(limit + 1)), throwsFormatException);
    await expectLater(
      codec.open(Uint8List.fromList([...fixture, 0])),
      throwsFormatException,
    );
  });
}
