import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/intelligence/index.dart';
import 'package:kct_vault/memories/engine.dart';

void main() {
  final now = DateTime(2026, 1, 1);
  final rows = [
    FrameInfo(
      'a',
      DateTime(2025, 3),
      tags: {'biển', 'nước'},
      people: {'p'},
      place: 'x',
    ),
    FrameInfo(
      'b',
      DateTime(2025, 3, 1, 1),
      tags: {'biển', 'nước', 'hoa'},
      place: 'x',
    ),
    FrameInfo('c', DateTime(2024), tags: {'cây'}),
  ];
  const sample = (id: 'a', label: 'nghỉ_dưỡng', yes: true);
  PhotoGraph graph(
    List<Sample> samples, {
    Set<String> hidden = const {},
    Map<String, Map<String, bool>> edits = const {},
  }) => PhotoGraph(rows, MemoryRules(hidden: hidden), {}, edits, samples, []);
  test('unseen image learned only from confirmed evidence', () {
    expect(graph([]).ask('nghỉ dưỡng', {}, now), isEmpty);
    final g = graph([sample]);
    final hits = g.ask('nghỉ dưỡng', {}, now);
    expect(hits.map((h) => h.id), ['a', 'b']);
    expect(hits.last.confirmed, false);
    expect(g.ask('ai là mẹ tôi', {}, now), isEmpty);
    expect(g.nodes['place:x'], {'a', 'b'});
    expect(g.ask('Ảnh Lan năm ngoái', {'p': 'Lan'}, now).single.id, 'a');
    expect(g.ask('Ảnh biển năm 2024', {}, now), isEmpty);
  });
  test('excluded samples cannot teach, corrections take precedence', () {
    for (final hidden in ['a:a', 'p:p', 'l:x']) {
      final g = graph([sample], hidden: {hidden});
      expect(g.ask('nghỉ dưỡng', {}, now), isEmpty);
      expect(g.nodes.values.any((v) => v.contains('a')), false);
    }
    expect(
      graph(
        [sample],
        edits: {
          'a': {'nghỉ_dưỡng': false},
        },
      ).ask('nghỉ dưỡng', {}, now),
      isEmpty,
    );
    expect(
      graph([
        sample,
        (id: 'b', label: 'nghỉ_dưỡng', yes: false),
      ]).ask('nghỉ dưỡng', {}, now).single.id,
      'a',
    );
  });
  test('pixel evidence and bounded similarity', () {
    final red = colors(Uint8List.fromList([255, 0, 0, 255]));
    expect(red, {'đỏ': 1.0});
    expect(cosine(red, {}), 0);
    expect(
      PhotoGraph(
        rows,
        MemoryRules(),
        {'b': red},
        {},
        [],
        [],
      ).ask('màu đỏ', {}, now).single.id,
      'b',
    );
  });

  test('sequence support, gap boundary and held-out precision', () {
    final frames = List.generate(
      7,
      (i) =>
          FrameInfo('$i', DateTime(2025, 1, 1, i == 6 ? 14 : i), tags: {'hoa'}),
    );
    final g = PhotoGraph(frames, MemoryRules(), {}, {}, [
      for (int i = 0; i < 6; i++) (id: '$i', label: 'vườn', yes: i < 4),
    ], []);
    expect(g.reliability['vườn'], closeTo(5 / 8, 1e-6));
    expect(g.nodes['cluster:2'], {'6'});
    expect(g.patterns['hoa → hoa'], 5);
    expect(g.ask('vườn', {}, now).any((h) => h.id == '5'), false);
  });
}
