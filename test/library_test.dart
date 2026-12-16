@TestOn('vm')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/remote_library.dart';
import 'package:kct_vault/sync.dart';

void main() {
  test('background conditions fail closed and work independently', () {
    expect(eligible(null, wifi: true, power: true), isFalse);
    expect(eligible(null, wifi: false, power: false), isTrue);
    for (final wifi in [true, false]) {
      for (final power in [true, false]) {
        final state = {'wifi': wifi, 'power': power};
        expect(eligible(state, wifi: true, power: true), wifi && power);
        expect(eligible(state, wifi: true, power: false), wifi);
        expect(eligible(state, wifi: false, power: true), power);
      }
    }
  });
  test('only verified or restored exact versions hide remote duplicates', () {
    final flags = <String, Object?>{
      'manifest.a': 'original',
      'restored.b': 'restored',
    };
    expect(linksFor(flags, 'a'), isEmpty);
    expect(linksFor(flags, 'b'), {'restored'});
    expect(flags['b'], isNull);
    flags['a'] = true;
    expect(linksFor(flags, 'a'), {'original'});
    expect(linksFor(flags, 'edited'), isEmpty);
  });
}
