import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/identity/mapping.dart';
import 'package:kct_vault/key_file.dart';

void main() {
  final key = base64Url.encode(List.filled(32, 1));
  final slot = mappingSlot(42, key);
  test('Separate vault and key scopes', () {
    expect(slot, isNot(mappingSlot(43, key)));
    expect(slot, isNot(mappingSlot(42, base64Url.encode(List.filled(32, 2)))));
    expect(slot, isNot(contains(key)));
    expect(() => mappingSlot(0, key), throwsFormatException);
  });
  test(
    'Local migration, stale changes, offline unlink preserve keys',
    () async {
      final memory = <String, String>{'key.42': key};
      var current = slot;
      final map = IdentityMapping(() async => current, (s) async => memory[s], (
        s,
        v,
      ) async {
        if (v == null) {
          memory.remove(s);
        } else {
          memory[s] = v;
        }
      });
      final first = LinkedGoogleAccount('one', 'a@example.org'),
          second = LinkedGoogleAccount('two', 'b@example.org');
      await map.replace(slot, null, first);
      expect(
        jsonDecode(memory[slot]!).keys,
        unorderedEquals(['version', 'iss', 'sub', 'email']),
      );
      expect(LinkedGoogleAccount.decode(memory[slot]!).subject, 'one');
      current = mappingSlot(43, key);
      await expectLater(
        map.replace(slot, first.encode(), second),
        throwsStateError,
      );
      current = slot;
      await map.replace(slot, first.encode(), second);
      await expectLater(
        map.replace(slot, first.encode(), null),
        throwsStateError,
      );
      expect(LinkedGoogleAccount.decode(memory[slot]!).subject, 'two');
      await map.replace(slot, second.encode(), null);
      expect(memory, {'key.42': key});
    },
  );
  test(
    'Re-export with a new password preserves the mapping',
    () async {
      final data = await KeyFile.wrap(42, key, 'new test passphrase');
      final recovered = await KeyFile.unwrap(data, 42, 'new test passphrase');
      expect(mappingSlot(42, recovered), slot);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
