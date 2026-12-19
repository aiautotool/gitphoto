import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'catalog.dart';
import 'kcv.dart';

class FaceSample {
  final String id, asset;
  final int revision;
  final Uint8List portrait;
  final Float32List vector;
  FaceSample(this.id, this.asset, this.revision, this.portrait, this.vector);
  factory FaceSample.fromMap(String asset, Map m) {
    final data = base64Decode(m['vector']);
    if (data.isEmpty || data.length % 4 != 0) throw const FormatException();
    return FaceSample(
      m['id'],
      asset,
      m['revision'],
      base64Decode(m['image']),
      Float32List.view(data.buffer, data.offsetInBytes, data.length ~/ 4),
    );
  }
  Map encode() => {
    'id': id,
    'revision': revision,
    'image': base64Encode(portrait),
    'vector': base64Encode(Uint8List.sublistView(vector)),
  };
  double? similarity(FaceSample other) {
    if (revision != other.revision ||
        vector.length != other.vector.length ||
        asset == other.asset) {
      return null;
    }
    double a = 0, b = 0, dot = 0;
    for (int i = 0; i < vector.length; i++) {
      final x = vector[i], y = other.vector[i];
      a += x * x;
      b += y * y;
      dot += x * y;
    }
    final score = dot / sqrt(a * b);
    return score.isFinite ? score : null;
  }
}

/// Device-only index. No GitHub client, upload queue or reusable vault key.
class PeopleIndex {
  final Directory dir;
  final String secret;
  PeopleIndex(this.dir, this.secret);
  final names = <String, String>{};
  final covers = <String, String>{};
  final links = <String, String>{};
  final separated = <String>{};
  final ignored = <String>{};
  final rejected = <String>{};
  final samples = <String, FaceSample>{};
  final seen = <String>{};
  File _path(String name) =>
      File('${dir.path}/${fingerprint(secret, name)}.local');
  Future<void> _write(String name, Map value) async {
    final dest = _path(name);
    final tmp = File('${dir.path}/${newId()}.tmp');
    final blob = await Kcv(
      fingerprint(secret, 'people/v1/$name'),
      secret,
    ).seal(recordBytes(value));
    try {
      await tmp.writeAsBytes(blob, flush: true);
      await tmp.rename(dest.path);
    } finally {
      if (await tmp.exists()) await tmp.delete();
    }
  }

  Future<Map?> _read(String name) async {
    final src = _path(name);
    if (!await src.exists()) return null;
    final data = await Kcv(
      fingerprint(secret, 'people/v1/$name'),
      secret,
    ).open(await src.readAsBytes());
    return jsonDecode(utf8.decode(data)) as Map;
  }

  Future<void> save() => _write('groups', {
    'names': names,
    'covers': covers,
    'links': links,
    'separated': separated.toList(),
    'ignored': ignored.toList(),
    'rejected': rejected.toList(),
  });
  Future<void> loadGroups() async {
    final m = await _read('groups');
    if (m == null) return;
    covers.addAll(Map<String, String>.from(m['covers'] ?? {}));
    names.addAll(Map<String, String>.from(m['names']));
    links.addAll(Map<String, String>.from(m['links']));
    separated.addAll(List<String>.from(m['separated'] ?? []));
    ignored.addAll(List<String>.from(m['ignored']));
    rejected.addAll(List<String>.from(m['rejected']));
  }

  Future<Set<String>> confirmedGroups(String asset) async {
    final record = await _read('asset/$asset');
    return {
      for (final face in record?['faces'] ?? [])
        if (links[face['id']] case final String group) group,
    };
  }

  Future<bool> loadAsset(String asset, {String? previous}) async {
    var m = await _read('asset/$asset');
    if (m == null && previous != null && previous != asset) {
      m = await _read('asset/$previous');
      if (m != null) {
        await _write('asset/$asset', m);
        await _path('asset/$previous').delete();
      }
    }
    if (m == null) return false;
    for (final value in m['faces']) {
      final f = FaceSample.fromMap(asset, value);
      if (!ignored.contains(f.id)) samples[f.id] = f;
    }
    seen.add(asset);
    return true;
  }

  Future<void> add(String asset, List<FaceSample> faces) async {
    if (seen.contains(asset)) return;
    await _write('asset/$asset', {
      'faces': faces.map((f) => f.encode()).toList(),
    });
    for (final f in faces) {
      samples[f.id] = f;
    }
    seen.add(asset);
  }

  String create(String label) {
    final id = newId();
    names[id] = label.trim();
    return id;
  }

  void assign(String face, String? group) {
    if (group != null && !names.containsKey(group)) {
      throw ArgumentError('Unknown group');
    }
    final old = links.remove(face);
    if (group != null) {
      separated.remove(face);
    } else if (old != null) {
      separated.add(face);
    }
    if (old != null && old != group) {
      rejected.add('$face/$old');
      if (covers[old] == face) covers.remove(old);
    }
    if (group != null) {
      links[face] = group;
      rejected.remove('$face/$group');
    }
  }

  void merge(String from, String to) {
    if (from == to || !names.containsKey(from) || !names.containsKey(to)) {
      return;
    }
    for (final f in links.keys.toList()) {
      if (links[f] == from) links[f] = to;
    }
    for (final pair in rejected.where((p) => p.endsWith('/$from')).toList()) {
      final id = pair.split('/').first;
      if (links[id] != to) rejected.add('$id/$to');
    }
    final cover = covers.remove(from);
    if (cover != null) covers[to] ??= cover;
    rejected.removeWhere(
      (p) =>
          p.endsWith('/$from') ||
          (p.endsWith('/$to') && links[p.split('/').first] == to),
    );
    names.remove(from);
  }

  void removeGroup(String id) {
    links.removeWhere((_, v) => v == id);
    covers.remove(id);
    rejected.removeWhere((p) => p.endsWith('/$id'));
    names.remove(id);
  }

  Future<void> ignore(String id) async {
    final sample = samples[id];
    if (sample == null) return;
    covers.removeWhere((_, v) => v == id);
    separated.remove(id);
    ignored.add(id);
    links.remove(id);
    samples.remove(id);
    await save();
    await _write('asset/${sample.asset}', {
      'faces': samples.values
          .where((f) => f.asset == sample.asset)
          .map((f) => f.encode())
          .toList(),
    });
  }

  List<FaceSample> similar(FaceSample anchor) {
    final group = links[anchor.id];
    if (group == null) return [];
    // Mean of unit vectors keeps each confirmed example equally weighted.
    // Never compare feature prints from different Vision revisions.
    final occupied = <String>{};
    final mean = Float32List(anchor.vector.length);
    for (final member in samples.values) {
      if (links[member.id] != group) continue;
      occupied.add(member.asset);
      if (member.revision != anchor.revision ||
          member.vector.length != mean.length) {
        continue;
      }
      final norm = sqrt(member.vector.fold<double>(0, (sum, x) => sum + x * x));
      if (!norm.isFinite || norm == 0) continue;
      for (var i = 0; i < mean.length; i++) {
        mean[i] += member.vector[i] / norm;
      }
    }
    final prototype = FaceSample(
      anchor.id,
      anchor.asset,
      anchor.revision,
      anchor.portrait,
      mean,
    );
    final scores = <String, double>{};
    for (final f in samples.values) {
      if (occupied.contains(f.asset) ||
          links.containsKey(f.id) ||
          ignored.contains(f.id) ||
          rejected.contains('${f.id}/$group')) {
        continue;
      }
      final score = anchor.similarity(f);
      final consensus = prototype.similarity(f);
      if (score != null && score > 0 && consensus != null && consensus > 0) {
        scores[f.id] = (score + consensus) / 2;
      }
    }
    final ids = scores.keys.toList()
      ..sort(
        (a, b) => scores[b] == scores[a]
            ? a.compareTo(b)
            : scores[b]!.compareTo(scores[a]!),
      );
    return ids.take(12).map((id) => samples[id]!).toList();
  }

  void clear() {
    for (final f in samples.values) {
      f.vector.fillRange(0, f.vector.length, 0);
      f.portrait.fillRange(0, f.portrait.length, 0);
    }
    samples.clear();
    seen.clear();
    links.clear();
    covers.clear();
    names.clear();
    separated.clear();
    ignored.clear();
    rejected.clear();
  }
}
