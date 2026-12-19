import 'engine.dart';

const discoveries = {'similar', 'echo', 'return', 'film', 'soon'};

List<FrameInfo> representatives(Iterable<FrameInfo> input, int limit) {
  final rows = input.toList()..sort((a, b) => a.date.compareTo(b.date));
  if (rows.length <= limit) return rows;
  return [
    for (var i = 0; i < limit; i++) rows[i * (rows.length - 1) ~/ (limit - 1)],
  ];
}

List<Story> discover(
  ({List<FrameInfo> frames, DateTime now, MemoryRules rules}) request,
) {
  final (:frames, :now, :rules) = request;
  final rows =
      frames
          .where(
            (f) =>
                rules.allows(f) &&
                !f.date.isAfter(now) &&
                f.date.millisecondsSinceEpoch != 0,
          )
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));
  final places = <String, Map<int, FrameInfo>>{},
      years = <int, Map<int, FrameInfo>>{};
  final days = <String, List<FrameInfo>>{};
  final bands = <int, FrameInfo>{};
  final pairs = <Story>[];
  final used = <String>{};
  final upcoming = <String, DateTime>{};
  for (int i = 1; i <= 7; i++) {
    final day = DateTime(now.year, now.month, now.day + i);
    upcoming['${day.month}/${day.day}'] = day;
  }
  void best(Map<int, FrameInfo> map, int key, FrameInfo f) {
    if (map[key] == null || map[key]!.score < f.score) map[key] = f;
  }

  for (final f in rows) {
    final d = f.date;
    final day = upcoming['${d.month}/${d.day}'];
    if (day != null && d.year < day.year) (days[dateKey(day)] ??= []).add(f);
    if (f.place != null) best(places[f.place!] ??= {}, d.year, f);
    best(years[d.year] ??= {}, d.month, f);
    if (f.hash == 0 || pairs.length >= 24) continue;
    // Eight disjoint bytes bound the candidate count per frame.
    for (int i = 0; i < 8; i++) {
      final key = i * 256 + ((f.hash >> (i * 8)) & 255);
      final a = bands[key];
      if (a == null) {
        bands[key] = f;
        continue;
      }
      if (used.contains(a.id)) {
        bands[key] = f;
        continue;
      }
      if (d.difference(a.date).inDays < 365 || !near(a.hash, f.hash)) continue;
      if (a.place == null || a.place != f.place) {
        if (!a.tags.any(f.tags.contains)) continue;
      }
      used.addAll([a.id, f.id]);
      pairs.add(
        Story(
          'echo:${a.id}:${f.id}',
          'echo',
          'Bố cục tương tự · ${a.date.year} – ${d.year}',
          [a.id, f.id],
        ),
      );
      break;
    }
  }
  final out = <Story>[];
  for (final key in days.keys.toList()..sort()) {
    final group = days[key]!;
    if (group.length < 3 || rules.hidden.contains('t:day')) continue;
    final d = DateTime.parse(key);
    out.add(
      Story(
        'soon:$key',
        'soon',
        'Sắp đến ngày ${d.day}/${d.month}',
        representatives(group, 30).map((f) => f.id).toList(),
      ),
    );
  }
  if (years.length >= 2 && !rules.hidden.contains('t:year')) {
    final picks = <FrameInfo>[];
    final groups = years.values.toList();
    for (int i = 0; i < 12 && picks.length < 30; i++) {
      for (final group in groups) {
        final list = group.values.toList()
          ..sort((a, b) => b.score.compareTo(a.score));
        if (i < list.length) picks.add(list[i]);
      }
    }
    final ids = representatives(picks, 30).map((f) => f.id).toList();
    if (ids.length >= 3) {
      out.add(
        Story(
          'film:${years.keys.first}:${years.keys.last}',
          'film',
          'Hành trình ${years.keys.first} – ${years.keys.last}',
          ids,
        ),
      );
    }
  }
  for (final group in places.values.where((g) => g.length >= 3)) {
    final picks = representatives(group.values, 30);
    out.add(
      Story(
        'return:${picks.first.id}',
        'return',
        'Cùng khu vực · ${group.length} năm có ảnh',
        picks.map((f) => f.id).toList(),
      ),
    );
  }
  return [...out, ...pairs, ...similarShots(rows)]
      .where(
        (s) =>
            !rules.hidden.contains('t:${s.kind}') &&
            !rules.hidden.contains('s:${s.id}'),
      )
      .toList();
}

// Input is already sorted and privacy-filtered. Compare at most eight
// neighbours per shot. A matching visual hash is never proof of file equality.
List<Story> similarShots(List<FrameInfo> rows) {
  final found = <Story>[], used = <String>{};
  for (int i = rows.length - 1; i > 0 && found.length < 12; i--) {
    final a = rows[i];
    if (a.hash == 0 || used.contains(a.id)) continue;
    final ids = [a.id];
    for (int j = i - 1; j >= 0 && i - j <= 8; j--) {
      final b = rows[j];
      if (a.date.difference(b.date) > const Duration(minutes: 2)) break;
      if (!used.contains(b.id) && !ids.contains(b.id) && near(a.hash, b.hash)) {
        ids.add(b.id);
      }
    }
    if (ids.length > 1) {
      used.addAll(ids);
      found.add(
        Story(
          'similar:${a.id}',
          'similar',
          'Ảnh gần giống · ${stamp(a.date)}',
          ids,
        ),
      );
    }
  }
  return found;
}
