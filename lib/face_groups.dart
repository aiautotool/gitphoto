import 'dart:math';
import 'dart:typed_data';

typedef FacePrint = ({
  String id,
  String asset,
  int revision,
  Float32List vector,
});

class _Bucket {
  final List<String> ids = [];
  final Set<String> assets = {};
  final Float32List sum;
  final int revision;
  _Bucket(int n, this.revision) : sum = Float32List(n);
  double norm = 0;
  double similarity(Float32List v) {
    double dot = 0;
    for (int i = 0; i < v.length; i++) {
      dot += sum[i] * v[i];
    }
    return norm == 0 ? 0 : dot / norm;
  }

  void add(FacePrint f, Float32List v) {
    ids.add(f.id);
    assets.add(f.asset);
    double squares = 0;
    for (int i = 0; i < v.length; i++) {
      sum[i] += v[i];
      squares += sum[i] * sum[i];
    }
    norm = sqrt(squares);
  }
}

// Temporary visual clusters only. Never turn a suggestion into a confirmed link.
List<List<String>> groupPortraits(List<FacePrint> input) {
  final groups = <_Bucket>[];
  final lookup = <(int, int, int), List<_Bucket>>{};
  for (final f in input) {
    final v = Float32List.fromList(f.vector);
    double squares = 0;
    final strongest = <int>[];
    for (int i = 0; i < v.length; i++) {
      final x = v[i];
      squares += x * x;
      if (strongest.length == 8 && x.abs() <= v[strongest.last].abs()) continue;
      final pos = strongest.indexWhere((j) => x.abs() > v[j].abs());
      strongest.insert(pos < 0 ? strongest.length : pos, i);
      if (strongest.length > 8) strongest.removeLast();
    }
    if (!squares.isFinite || squares == 0) {
      groups.add(_Bucket(0, f.revision)..ids.add(f.id));
      continue;
    }
    final length = sqrt(squares);
    for (int i = 0; i < v.length; i++) {
      v[i] /= length;
    }
    final keys = [
      for (final i in strongest) (f.revision, v.length, v[i] < 0 ? -i - 1 : i),
    ];
    final candidates = <_Bucket>{};
    if (groups.length < 96) {
      candidates.addAll(
        groups.where(
          (g) => g.revision == f.revision && g.sum.length == v.length,
        ),
      );
    } else {
      for (final key in keys) {
        candidates.addAll((lookup[key] ?? <_Bucket>[]).reversed.take(16));
      }
    }
    _Bucket? best;
    double high = 0.8;
    for (final group in candidates) {
      if (group.assets.contains(f.asset)) continue;
      final score = group.similarity(v);
      if (score >= high) {
        best = group;
        high = score;
      }
    }
    if (best == null) {
      best = _Bucket(v.length, f.revision);
      groups.add(best);
    }
    best.add(f, v);
    if (best.ids.length <= 3) {
      for (final key in keys) {
        final entries = lookup[key] ??= [];
        if (!entries.contains(best)) entries.add(best);
      }
    }
  }
  groups.sort((a, b) {
    final d = b.ids.length.compareTo(a.ids.length);
    return d == 0 ? a.ids.first.compareTo(b.ids.first) : d;
  });
  return groups.map((g) => g.ids).toList();
}
