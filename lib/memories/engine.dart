import '../learning/engine.dart';
import 'dart:math';
import 'dart:typed_data';

String dateKey(DateTime d) => d.toIso8601String().substring(0, 10);
String stamp(DateTime d) => '${d.day}/${d.month}/${d.year}';
const kinds = {
  'similar': 'Ảnh gần giống',
  'soon': 'Sắp đến ngày',
  'film': 'Phim ngắn',
  'return': 'Nơi từng đến',
  'echo': 'Ngày ấy và bây giờ',
  'day': 'Ngày này năm xưa',
  'event': 'Sự kiện',
  'week': 'Tuần qua',
  'month': 'Theo tháng',
  'year': 'Theo năm',
  'person': 'Người',
  'growth': 'Qua các năm',
  'trip': 'Chuyến đi',
  'past': 'Nhìn lại',
  'saved': 'Đã lưu',
};

class FrameInfo {
  final String id;
  final DateTime date;
  final Set<String> tags, people;
  final int quality, hash;
  final bool favorite;
  final String? place;
  const FrameInfo(
    this.id,
    this.date, {
    this.tags = const {},
    this.people = const {},
    this.quality = 50,
    this.hash = 0,
    this.favorite = false,
    this.place,
  });
  int get score => quality + (favorite ? 35 : 0);
}

// 32x32 RGBA thumbnail. Horizontal gradient hash, Laplacian detail and clipping.
({int quality, int hash}) inspectFrame(Uint8List rgba) {
  if (rgba.length != 4096) throw const FormatException();
  final lum = List.generate(
    1024,
    (i) =>
        (rgba[i * 4] * 77 + rgba[i * 4 + 1] * 150 + rgba[i * 4 + 2] * 29) >> 8,
  );
  int sharp = 0, clipped = 0, hash = 0;
  for (int y = 1; y < 31; y++) {
    for (int x = 1; x < 31; x++) {
      final i = y * 32 + x, v = lum[i];
      if (v < 12 || v > 243) clipped++;
      sharp += (4 * v - lum[i - 1] - lum[i + 1] - lum[i - 32] - lum[i + 32])
          .abs();
    }
  }
  for (int y = 2; y < 32; y += 4) {
    for (int x = 1; x < 25; x += 3) {
      final i = y * 32 + x;
      hash = (hash << 1) | (lum[i] > lum[i + 3] ? 1 : 0);
    }
  }
  return (
    quality: (65 * min(1, sharp / 27000) + 35 * (1 - clipped / 900)).round(),
    hash: hash,
  );
}

bool near(int a, int b) {
  if (a == 0 || b == 0) return false;
  var bits = a ^ b;
  for (int i = 0; i < 6 && bits != 0; i++) {
    bits &= bits - 1;
  }
  return bits == 0;
}

class Story {
  final String id, kind, title;
  final List<String> ids;
  final int rank;
  const Story(this.id, this.kind, this.title, this.ids, {this.rank = 0});
  Map<String, dynamic> encode() => {'title': title, 'ids': ids, 'kind': kind};
}

class MemoryRules {
  final Set<String> hidden;
  final List<List<String>> ranges;
  final LearningEngine? learning;
  final bool enabled;
  MemoryRules({
    this.enabled = true,
    this.hidden = const {},
    this.ranges = const [],
    this.learning,
  });
  bool allows(FrameInfo f) {
    if (!enabled ||
        hidden.contains('a:${f.id}') ||
        f.people.any((p) => hidden.contains('p:$p')) ||
        (f.place != null && hidden.contains('l:${f.place}'))) {
      return false;
    }
    final day = dateKey(f.date);
    return !ranges.any(
      (r) => day.compareTo(r.first) >= 0 && day.compareTo(r.last) <= 0,
    );
  }
}

List<Story> compose(
  List<FrameInfo> all,
  DateTime now,
  MemoryRules rules, {
  Map<String, String> names = const {},
  bool adjacent = false,
}) {
  if (!rules.enabled) return [];
  final photos =
      all
          .where(
            (f) =>
                rules.allows(f) &&
                !f.date.isAfter(now) &&
                f.date.millisecondsSinceEpoch != 0,
          )
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));
  final groups = <String, List<FrameInfo>>{}, titles = <String, String>{};
  void put(String key, String title, FrameInfo f) {
    (groups[key] ??= []).add(f);
    titles[key] = title;
  }

  FrameInfo? last;
  String event = '';
  final today = DateTime(now.year, now.month, now.day);
  final anniversary = {
    for (int i = adjacent ? -1 : 0; i <= (adjacent ? 1 : 0); i++)
      dateKey(DateTime(now.year, now.month, now.day + i)).substring(5),
  };
  for (final f in photos) {
    final d = f.date, day = dateKey(d), month = day.substring(0, 7);
    if (d.year < now.year && anniversary.contains(day.substring(5))) {
      put(
        'day:$day',
        day.substring(5) == dateKey(now).substring(5)
            ? 'Ngày này ${now.year - d.year} năm trước'
            : stamp(d),
        f,
      );
    }
    if (!d.isBefore(DateTime(now.year, now.month, now.day - 6))) {
      put('week:${dateKey(today)}', 'Bảy ngày qua', f);
    }
    put('month:$month', 'Tháng ${d.month} · ${d.year}', f);
    put('year:${d.year}', 'Năm ${d.year}', f);
    if (d.year <= now.year - 2 && f.favorite) {
      put('past:${d.year}', 'Yêu thích năm ${d.year}', f);
    }
    for (final person in f.people) {
      if (names.containsKey(person)) {
        put('person:$person', names[person]!, f);
        put('growth:$person', '${names[person]} qua các năm', f);
      }
    }
    final gap = last == null ? null : d.difference(last.date);
    if (last == null ||
        gap == null ||
        gap.inMinutes > 180 ||
        dateKey(last.date) != day ||
        !(f.tags.any(last.tags.contains) ||
            f.people.any(last.people.contains) ||
            f.place != null && f.place == last.place ||
            gap.inMinutes <= 12 &&
                f.hash != 0 &&
                last.hash != 0 &&
                nearLoose(f.hash, last.hash))) {
      event = 'event:$day:${d.millisecondsSinceEpoch}';
    }
    put(event, stamp(d), f);
    last = f;
  }
  final visited = <String, List<FrameInfo>>{};
  for (final photo in photos) {
    if (photo.place != null) (visited[photo.place!] ??= []).add(photo);
  }
  if (visited.length > 1) {
    final base = visited.values.reduce((a, b) => a.length > b.length ? a : b);
    final home = base.first.place!.split(',').map(double.parse).toList();
    for (final group in visited.values) {
      final point = group.first.place!.split(',').map(double.parse).toList();
      if (max((point[0] - home[0]).abs(), (point[1] - home[1]).abs()) < 0.6) {
        continue;
      }
      DateTime? first, prev;
      for (final f in group) {
        if (prev == null || f.date.difference(prev).inHours > 48) {
          first = f.date;
        }
        put(
          'trip:${f.place}:${dateKey(first!)}',
          'Chuyến đi · ${stamp(first)}',
          f,
        );
        prev = f.date;
      }
    }
  }
  final stories = <Story>[];
  final used = <String>{};
  for (final e in groups.entries) {
    final kind = e.key.split(':').first;
    if (e.value.length < 3 ||
        rules.hidden.contains('t:$kind') ||
        rules.hidden.contains('s:${e.key}')) {
      continue;
    }
    if (kind == 'growth' && e.value.first.date.year == e.value.last.date.year) {
      continue;
    }
    final sorted = e.value
      ..sort((a, b) {
        final diff = b.score.compareTo(a.score);
        return diff != 0 ? diff : a.id.compareTo(b.id);
      });
    final picks = <FrameInfo>[];
    for (final f in sorted) {
      if (picks.any((p) => p.id == f.id || near(p.hash, f.hash))) continue;
      picks.add(f);
      if (picks.length == 30) break;
    }
    if (picks.length < 3) continue;
    picks.sort((a, b) => a.date.compareTo(b.date));
    final ids = picks.map((p) => p.id).toList();
    final signature = '$kind/${ids.join("/")}';
    if (!used.add(signature)) continue;
    final tags = <String, int>{};
    for (final f in picks) {
      for (final t in f.tags) {
        tags[t] = (tags[t] ?? 0) + 1;
      }
    }
    final topic = tags.entries
        .where((t) => t.value * 2 > picks.length)
        .map((e) => e.key)
        .firstOrNull;
    final title = kind == 'event' && topic != null
        ? '${topic.replaceAll("_", " ")} · ${titles[e.key]}'
        : titles[e.key]!;
    final score =
        (kind == 'day'
            ? 200
            : kind == 'event'
            ? 50
            : 0) +
        (rules.learning?.bonus(kind, topic) ?? 0) +
        picks.fold<int>(0, (s, f) => s + f.score) ~/ picks.length;
    stories.add(Story(e.key, kind, title, ids, rank: score));
  }
  stories.sort(
    (a, b) =>
        b.rank != a.rank ? b.rank.compareTo(a.rank) : b.id.compareTo(a.id),
  );
  return stories;
}

bool nearLoose(int a, int b) {
  var v = a ^ b;
  for (int i = 0; i < 23 && v != 0; i++) {
    v &= v - 1;
  }
  return v == 0;
}
