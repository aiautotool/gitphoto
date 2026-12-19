import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/learning/engine.dart';

void main() {
  const tags = [
    {'biển'},
    {'biển'},
    {'núi'},
  ];
  test('learning is per vault, reversible and survives reload', () {
    final a = LearningEngine()..toggle('a', 'trip', tags);
    final b = LearningEngine.restore(a.encode());
    expect(b.bonus('trip', 'biển'), 15);
    expect(b.bonus('event', 'núi'), 0);
    b.toggle('a', 'trip', []);
    expect(b.bonus('trip', 'biển'), 0);
    expect(a.bonus('trip', 'biển'), 15);
  });
  test('disabled and reset favorites never affect later votes', () {
    final a = LearningEngine()
      ..toggle('a', 'trip', tags)
      ..reset()
      ..enabled = false
      ..toggle('b', 'trip', tags);
    final b = LearningEngine.restore(a.encode());
    expect(b.likes, {'a', 'b'});
    expect(b.bonus('trip', 'biển'), 0);
    b.enabled = true;
    expect(b.bonus('trip', 'biển'), 0);
    b.toggle('c', 'trip', tags);
    for (final id in ['a', 'b']) {
      b.toggle(id, 'trip', tags);
    }
    expect(b.bonus('trip', 'biển'), 15);
  });
  test('legacy favorites keep their original ranking', () {
    final a = LearningEngine.restore({
      'likes': ['a'],
      'weights': {'trip': 1},
    });
    expect(a.bonus('trip', null), 10);
    a.toggle('a', 'trip', []);
    expect(a.bonus('trip', null), 0);
  });
}
