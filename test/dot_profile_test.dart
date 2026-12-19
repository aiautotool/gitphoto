@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/dot/profile.dart';
import 'package:kct_vault/smart_store.dart';
import 'package:kct_vault/kcv.dart';

void main() {
  test(
    'Dot local sealed profile, restart, vault isolation and erasure',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      final a = SmartStore(base64Url.encode(randomBytes(32)), dir);
      final b = SmartStore(base64Url.encode(randomBytes(32)), dir);
      final p = DotProfile()
        ..vote('private-topic', 1)
        ..sunday = true;
      await p.save(a);
      expect(
        latin1.decode(await (dir.listSync().single as File).readAsBytes()),
        isNot(contains('private-topic')),
      );
      expect((await DotProfile.load(b)).weights, isEmpty);
      final restored = await DotProfile.load(a);
      expect(restored.weights['private-topic'], 1);
      expect(restored.due(DateTime(2026, 12, 20)), true);
      restored.last = '20261220';
      expect(restored.due(DateTime(2026, 12, 20)), false);
      restored.paused = true;
      expect(restored.due(DateTime(2026, 12, 27)), false);
      restored.clear();
      await restored.save(a);
      expect((await DotProfile.load(a)).weights, isEmpty);
      expect(await a.events(), isEmpty);
    },
  );
  test('Vision pause has distinct reasons', () {
    expect(visionPauseReason({'reason': 'battery'}), contains('15%'));
    expect(visionPauseReason({'reason': 'thermal'}), contains('nóng'));
    expect(visionPauseReason(null), contains('Vision'));
  });
}
