import 'dart:convert';
import '../tags.dart';

class SearchService {
  final bool pending, unclassified, duplicates;
  final bool Function(String) text;
  SearchService._(
    this.text,
    this.pending,
    this.unclassified, [
    this.duplicates = false,
  ]);
  factory SearchService(String query, {DateTime? clock}) {
    final now = clock ?? DateTime.now(), scope = queryScope(query);
    final raw = scope == null ? query : query.substring(0, scope.start);
    if (raw.contains('|') || raw.contains('#') || raw.startsWith('-')) {
      return SearchService._(compileQuery(query), false, false);
    }
    var q = fold(raw);
    bool strip(String phrase) {
      final pattern = RegExp('(?:^| )($phrase)(?= |\$)');
      if (!pattern.hasMatch(q)) return false;
      q = q.replaceAll(pattern, ' ').trim();
      return true;
    }

    final duplicates = strip('anh trung trong vault|anh trung|duplicates');
    final pending = strip('chua sao luu|not backed up');
    final unclassified = strip('chua phan loai|unclassified');
    final photos = strip(
      'nhung khong co video|khong co video|bo video|without videos',
    );
    final videos = strip('video|videos');
    DateTime? start, end;
    if (strip('thang truoc|last month')) {
      start = DateTime(now.year, now.month - 1);
      end = DateTime(now.year, now.month, 0);
    } else if (strip('nam ngoai|last year')) {
      start = DateTime(now.year - 1);
      end = DateTime(now.year - 1, 12, 31);
    } else if (strip('hom nay|today')) {
      start = end = DateTime(now.year, now.month, now.day);
    }
    q = q
        .replaceFirst(
          RegExp(
            r'^(tim |show |find )?(anh |photos |pictures |hinh )?(di |of )?',
          ),
          '',
        )
        .trim();
    if (q == 'anh' || q == 'photos') q = '';
    q = aliases[q] ?? q;
    final compiled = compileQuery(
      scopedQuery(
        q,
        photos
            ? 'p'
            : videos
            ? 'v'
            : 'a',
        start,
        end,
      ),
    );
    final filter = scope == null
        ? null
        : compileQuery(query.substring(scope.start).trim());
    return SearchService._(
      (index) => compiled(index) && (filter == null || filter(index)),
      pending,
      unclassified,
      duplicates,
    );
  }
  bool matches(
    String index, {
    required bool saved,
    required bool classified,
    bool duplicate = false,
  }) =>
      (!duplicates || duplicate) &&
      (!pending || !saved) &&
      (!unclassified || !classified) &&
      text(index);
}

// Compare every resource, including the paired video in a Live Photo.
// Only decrypted manifests from one vault are passed to this function.
Set<String> duplicateIds(Map<String, Map> manifests) {
  final first = <String, String>{}, hits = <String>{};
  for (final e in manifests.entries) {
    final files = e.value['files'];
    if (files is! List ||
        files.isEmpty ||
        files.any(
          (f) =>
              f is! Map ||
              f['size'] is! int ||
              f['size'] <= 0 ||
              f['parts'] is! List ||
              f['parts'].isEmpty ||
              !(f['parts'] as List).every((p) => p is String && p.isNotEmpty),
        )) {
      continue;
    }
    final key = jsonEncode([
      for (final f in files) [f['size'], f['parts']],
    ]);
    final id = first.putIfAbsent(key, () => e.key);
    if (id != e.key) hits.addAll([id, e.key]);
  }
  return hits;
}
