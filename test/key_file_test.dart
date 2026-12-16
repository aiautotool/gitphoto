@TestOn('vm')
library;

import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/key_file.dart';
import 'package:kct_vault/kcv.dart';

void main() {
  test('Node KCVK v1 interoperability', () async {
    final fixture = base64Decode(
      'S0NWSwEBAQEBAQEBAQEBAQEBAQEBAgICAgICAgICAgIC+0l8vuqgQsNZWG1M5Bz/qLGeh1camo4QdrLJY9Eocz6ii3x1eZlS+JHKYBSDlLRLxtta60SXEtE=',
    );
    expect(
      await KeyFile.unwrap(fixture, 42, 'test mật khẩu độc lập'),
      base64Url.encode(List.filled(32, 3)),
    );
  });

  test(
    'key export/import, password, repo binding, tamper and length',
    () async {
      const pass = 'this-is-a-test-only';
      final key = base64Url.encode(randomBytes(32));
      final file = await KeyFile.wrap(42, key, pass);
      expect(file.length, 89);
      expect(await KeyFile.unwrap(file, 42, pass), key);
      await expectLater(
        KeyFile.unwrap(file, 43, pass),
        throwsA(isA<WrongVault>()),
      );
      await expectLater(
        KeyFile.unwrap(file, 42, 'incorrect password'),
        throwsA(anything),
      );
      await expectLater(
        KeyFile.unwrap(file.sublist(1), 42, pass),
        throwsFormatException,
      );
      file[42] ^= 1;
      await expectLater(KeyFile.unwrap(file, 42, pass), throwsA(anything));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
