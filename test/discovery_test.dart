import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/memories/discovery.dart';
import 'package:kct_vault/memories/engine.dart';
import 'package:flutter/foundation.dart';

void main() {
  final now = DateTime(2026, 12, 30);
  final frames = [
    for (int y = 2022; y <= 2024; y++)
      FrameInfo(
        '$y',
        DateTime(y, 1, 2),
        hash: 12345,
        place: 'x',
        people: {'p'},
      ),
    FrameInfo('future', DateTime(2027, 1, 2), place: 'x'),
  ];
  test(
    'agent across year boundary produces traceable local discoveries',
    () async {
      final result = await compute(discover, (
        frames: frames,
        now: now,
        rules: MemoryRules(),
      ));
      expect(result.map((s) => s.kind).toSet(), {
        'soon',
        'film',
        'return',
        'echo',
      });
      expect(result.first.id, 'soon:2027-01-02');
      expect(result.expand((s) => s.ids), isNot(contains('future')));
      expect(result.last.ids, ['2022', '2023']);
    },
  );
  test('privacy precedes discovery and shared evidence is required', () {
    for (final h in ['p:p', 'l:x']) {
      expect(
        discover((frames: frames, now: now, rules: MemoryRules(hidden: {h}))),
        isEmpty,
      );
    }
    final filtered = discover((
      frames: frames,
      now: now,
      rules: MemoryRules(
        hidden: {'t:day', 't:year', 't:return', 's:echo:2022:2023'},
      ),
    ));
    expect(filtered, isEmpty);
    expect(
      discover((
        frames: [frames.first, FrameInfo('other', DateTime(2025), hash: 12345)],
        now: now,
        rules: MemoryRules(),
      )),
      isEmpty,
    );
  });
  test('film spans decades in order and respects native render limit', () {
    final result = discover((
      frames: [for (int i = 1980; i <= 2025; i++) FrameInfo('$i', DateTime(i))],
      now: now,
      rules: MemoryRules(),
    )).singleWhere((story) => story.kind == "film");
    expect(result.ids.length, 30);
    expect(result.ids.first, '1980');
    expect(result.ids.last, '2025');
  });
}
