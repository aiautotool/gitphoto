import 'dart:math';
import 'dart:typed_data';
import '../memories/engine.dart';
import '../tags.dart';

const version = 'kcv-concepts-1';
typedef Vector = Map<String, double>;
typedef Hit = ({String id, double score, String evidence, bool confirmed});
typedef Sample = ({String id, String label, bool yes});
Vector colors(Uint8List rgba) {
  final v = <String, double>{};
  for (int i = 0; i < rgba.length; i += 4) {
    final r = rgba[i],
        g = rgba[i + 1],
        b = rgba[i + 2],
        hi = max(r, max(g, b)),
        lo = min(r, min(g, b));
    final c = hi < 48
        ? 'đen'
        : hi - lo < 32
        ? (lo > 205 ? 'trắng' : 'xám')
        : r == hi
        ? (g > r * .75 ? 'vàng' : 'đỏ')
        : g == hi
        ? 'xanh_lá'
        : 'xanh_dương';
    v[c] = (v[c] ?? 0) + 4 / rgba.length;
  }
  return v;
}

double cosine(Vector a, Vector b) {
  double norm(Vector v) => v.values.fold(0.0, (x, y) => x + y * y);
  final d = sqrt(norm(a) * norm(b));
  if (d == 0) return 0;
  return (a.entries.fold<double>(0, (s, e) => s + e.value * (b[e.key] ?? 0)) /
          d)
      .clamp(0, 1);
}

class Concepts {
  final buckets = <Vector>[];
  void learn(Vector v) {
    if (v.isEmpty) return;
    final p = buckets.where((b) => cosine(v, b) >= .72).firstOrNull;
    if (p == null) {
      if (buckets.length < 8) buckets.add({...v});
      return;
    }
    for (final e in v.entries) {
      p[e.key] = (p[e.key] ?? 0) + e.value;
    }
  }

  double match(Vector v) =>
      buckets.fold<double>(0, (s, b) => max(s, cosine(v, b)));
}

class PhotoGraph {
  final reliability = <String, double>{};
  final contextTags = <String, Set<String>>{};
  final nodes = <String, Set<String>>{};
  final photos = <String, FrameInfo>{};
  final vectors = <String, Vector>{};
  final positive = <String, Concepts>{}, negative = <String, Concepts>{};
  final votes = <String, Map<String, bool>>{};
  final patterns = <String, int>{};
  final rejected = <String, Set<String>>{};
  void link(String node, String id) => (nodes[node] ??= {}).add(id);
  PhotoGraph(
    List<FrameInfo> frames,
    MemoryRules rules,
    Map<String, Vector> features,
    Map<String, Map<String, bool>> edits,
    List<Sample> feedback,
    List<Story> stories,
  ) {
    final ordered = frames.where(rules.allows).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    FrameInfo? prev;
    int cluster = 0;
    for (final f in ordered) {
      photos[f.id] = f;
      final v = <String, double>{
        ...?features[f.id],
        for (final t in f.tags) t: 1,
      };
      for (final e in (edits[f.id] ?? const <String, bool>{}).entries) {
        v.remove(e.key);
        if (!e.value) (rejected[f.id] ??= {}).add(e.key);
      }
      vectors[f.id] = v;
      for (final t in f.tags) {
        link('tag:$t', f.id);
      }
      for (final p in f.people) {
        link('person:$p', f.id);
      }
      if (f.place != null) link('place:${f.place}', f.id);
      link('date:${dateKey(f.date)}', f.id);
      if (prev == null || f.date.difference(prev.date).inHours >= 4) {
        cluster++;
      } else if (prev.tags.isNotEmpty && f.tags.isNotEmpty) {
        final pair = '${prev.tags.first} → ${f.tags.first}';
        patterns[pair] = (patterns[pair] ?? 0) + 1;
      }
      link('cluster:$cluster', f.id);
      contextTags[f.id] = {
        'cluster:$cluster',
        if (f.place != null) 'place:${f.place}',
        for (final p in f.people) 'person:$p',
      };
      prev = f;
    }
    patterns.removeWhere((_, n) => n < 3);
    for (final s in stories) {
      if (rules.hidden.contains('s:${s.id}') ||
          rules.hidden.contains('t:${s.kind}') ||
          !s.ids.every(photos.containsKey)) {
        continue;
      }
      for (final id in s.ids) {
        link('story:${s.id}', id);
      }
    }
    for (final id in photos.keys) {
      for (final e in (edits[id] ?? const <String, bool>{}).entries) {
        (votes[e.key] ??= {})[id] = e.value;
      }
    }
    for (final s in feedback) {
      if (photos.containsKey(s.id) && edits[s.id]?[s.label] == null) {
        (votes[s.label] ??= {})[s.id] = s.yes;
      }
    }
    for (final e in votes.entries) {
      for (final item in e.value.entries) {
        final v = {...vectors[item.key]!}..remove(e.key);
        ((item.value ? positive : negative)[e.key] ??= Concepts()).learn(v);
      }
      // Estimate precision on held-out votes. Never train on model output.
      final sample = e.value.entries.take(64).toList();
      if (sample.length < 6 || !sample.any((v) => !v.value)) continue;
      int correct = 0, matched = 0;
      for (final held in sample) {
        final prototype = Concepts();
        for (final other in sample) {
          if (other.key != held.key && other.value) {
            prototype.learn({...vectors[other.key]!}..remove(e.key));
          }
        }
        if (prototype.match({...vectors[held.key]!}..remove(e.key)) >= .72) {
          matched++;
          if (held.value) correct++;
        }
      }
      if (matched >= 3) reliability[e.key] = (correct + 1) / (matched + 2);
    }
  }
  List<Hit> ask(String input, Map<String, String> names, DateTime now) {
    var q = fold(input).replaceAll(RegExp(r'[?.,!]'), ' ').trim();
    int? year;
    final y = RegExp(r'\b(19|20)\d{2}\b').firstMatch(q);
    if (y != null) {
      year = int.parse(y[0]!);
      q = q.replaceFirst(y[0]!, '');
    }
    if (q.contains('nam ngoai')) {
      year = now.year - 1;
      q = q.replaceFirst('nam ngoai', '');
    }
    if (q.contains('nam nay')) {
      year = now.year;
      q = q.replaceFirst('nam nay', '');
    }
    q = q
        .replaceAll(
          RegExp(
            r'\b(co bao nhieu|bao nhieu|cho toi xem|tim|anh|chup|hinh|vao|nam|cua|mau)\b',
          ),
          ' ',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final people = names.entries
        .where((e) => fold(e.value) == q && q.isNotEmpty)
        .toList();
    if (people.length > 1) return [];
    final person = people.firstOrNull?.key;
    if (q.isEmpty && year == null) return [];
    final tag =
        positive.keys.where((k) => fold(k) == q).firstOrNull ??
        [
          ...taxonomy.keys,
          "đen",
          "trắng",
          "xám",
          "đỏ",
          "vàng",
          "xanh_lá",
          "xanh_dương",
        ].where((k) => fold(k) == q).firstOrNull ??
        canonical(q);
    final exact = person == null ? nodes['tag:$tag'] : nodes['person:$person'];
    final anchors = <String>{};
    for (final e in votes[tag]?.entries ?? const <MapEntry<String, bool>>[]) {
      if (e.value) anchors.addAll(contextTags[e.key]!);
    }
    final hits = <Hit>[];
    for (final f in photos.values) {
      if (year != null && f.date.year != year) continue;
      final id = f.id;
      final vote = votes[tag]?[id];
      if (person == null &&
          (vote == false || rejected[id]?.contains(tag) == true)) {
        continue;
      }
      final direct = exact?.contains(id) == true;
      final v = vectors[id]!;
      final similarity = person != null
          ? 0.0
          : (positive[tag]?.match(v) ?? 0) -
                .5 * (negative[tag]?.match(v) ?? 0);
      final strength = person != null ? 0.0 : v[tag] ?? 0.0;
      final verified = person != null ? direct : vote == true;
      if (!verified &&
          !direct &&
          q.isNotEmpty &&
          similarity < .72 &&
          strength < .45) {
        continue;
      }
      final evidence = verified
          ? 'Đã xác nhận'
          : q.isEmpty
          ? 'Ngày chụp'
          : direct
          ? 'Nhãn ảnh'
          : similarity >= .72
          ? 'Giống ảnh đã dạy'
          : 'Màu hoặc nhãn ảnh';
      final nearby = contextTags[id]!.any(anchors.contains);
      final inferred =
          similarity * (0.8 + 0.2 * (reliability[tag] ?? 1)) +
          (nearby ? 0.03 : 0);
      final score = verified
          ? 1.0
          : direct || q.isEmpty
          ? 0.95
          : max(strength, inferred).clamp(0.0, .94);
      hits.add((
        id: id,
        score: score,
        evidence: !verified && !direct && similarity >= .72 && score < .90
            ? '$evidence · Cần xác nhận'
            : evidence,
        confirmed: verified,
      ));
    }
    hits.sort((a, b) {
      final d = b.score.compareTo(a.score);
      return d != 0 ? d : photos[b.id]!.date.compareTo(photos[a.id]!.date);
    });
    return hits;
  }
}
