import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/face_groups.dart';

void main() {
  FacePrint f(String id, String asset, List<double> v, {int rev = 2}) =>
      (id: id, asset: asset, revision: rev, vector: Float32List.fromList(v));
  test(
    'one tile for similar portraits, no co-occurring faces or incompatible prints',
    () async {
      final groups = await compute(groupPortraits, [
        f('a', 'x', [1, 0]),
        f('b', 'y', [.98, .1]),
        f('c', 'x', [1, 0]),
        f('d', 'z', [0, 1]),
        f('e', 'w', [1, 0], rev: 1),
        f('bad', 'v', [0, 0]),
      ]);
      expect(groups.first, ['a', 'b']);
      expect(groups.length, 5);
      expect(groups.expand((g) => g).toSet().length, 6);
    },
  );
  test(
    'large index preserves every portrait and retrieves repeated vectors',
    () {
      final rows = [
        for (int i = 0; i < 150; i++)
          f('$i', '$i', List.generate(150, (j) => i == j ? 1.0 : 0.0)),
      ];
      final result = groupPortraits([
        ...rows,
        f('copy', 'another', rows.last.vector),
      ]);
      expect(result.first, ['149', 'copy']);
      expect(result.length, 150);
      expect(groupPortraits([]), isEmpty);
    },
  );
}
