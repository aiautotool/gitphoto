import 'package:unorm_dart/unorm_dart.dart' as unicode;

const taxonomy = <String, String>{
  'biển': 'beach|ocean|sea|coast|coastline|seashore|seaside|bãi biển',
  'núi': 'mountain|mountains|mountain range|hill',
  'thiên_nhiên': 'nature|landscape|forest|outdoors|rừng',
  'hoa': 'flower|flowers|blossom|bouquet',
  'cây': 'tree|trees|plant|plants|vegetation',
  'thú_cưng': 'pet|pets',
  'chó': 'dog|dogs|puppy|canine',
  'mèo': 'cat|cats|kitten|feline',
  'đồ_ăn': 'food|meal|dish|cuisine|dessert|pizza|cake|bread|fruit|món ăn',
  'đồ_uống': 'drink|beverage|tea',
  'cà_phê': 'coffee|espresso|latte|cappuccino|coffee cup',
  'người': 'person|people|human|portrait|selfie',
  'thành_phố': 'city|cityscape|urban|skyline',
  'kiến_trúc': 'architecture|building|buildings|bridge|tower|house',
  'phương_tiện':
      'vehicle|transportation|car|train|bicycle|motorcycle|airplane|boat|ô tô|xe',
  'tài_liệu': 'document|paper|receipt|text|book',
  'ảnh_màn_hình': 'screenshot|screen shot|screen capture',
  'thể_thao': 'sports|sport|soccer|football|tennis|basketball',
  'sự_kiện': 'event|concert|festival|party',
  'hoàng_hôn': 'sunset|dusk',
  'bầu_trời': 'sky|clouds|cloud',
  'nước': 'water|river|lake|waterfall',
  'tuyết': 'snow|snowy',
};
String fold(String value) => unicode
    .nfd(value.toLowerCase())
    .replaceAll(RegExp(r'[\u0300-\u036f]'), '')
    .replaceAll('đ', 'd')
    .replaceAll(RegExp(r'[#_\s]+'), ' ')
    .trim();
final aliases = <String, String>{
  for (final e in taxonomy.entries)
    for (final alias in [e.key, ...e.value.split('|')]) fold(alias): e.key,
};
String canonical(String name) =>
    aliases[fold(name)] ??
    unicode.nfc(
      name
          .trim()
          .toLowerCase()
          .replaceAll('#', '')
          .replaceAll(RegExp(r'\s+'), '_'),
    );
Map<String, double> classify(Map<String, double> scores) {
  final best = <String, double>{};
  void add(String tag, double score) {
    if (score > (best[tag] ?? 0)) best[tag] = score;
  }

  for (final e in scores.entries) {
    if (!e.value.isFinite || e.value < .45 || e.value > 1) continue;
    for (final part in e.key.split(',')) {
      final tag = aliases[fold(part)];
      if (tag == null) continue;
      add(tag, e.value);
      if (tag == 'chó' || tag == 'mèo') add('thú_cưng', e.value);
      if (['biển', 'núi', 'cây', 'hoa'].contains(tag)) {
        add('thiên_nhiên', e.value);
      }
      if (tag == 'cà_phê') add('đồ_uống', e.value);
    }
  }
  return Map.fromEntries(
    (best.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(
      12,
    ),
  );
}

class Labels {
  Map<String, double> scores = {};
  String status = 'AI_PENDING', model = '';
  final edits = <String, bool>{};
  Set<String> get tags => {
    for (final e in scores.entries)
      if (e.value >= .75 && edits[e.key] != false) e.key,
    for (final e in edits.entries)
      if (e.value) e.key,
  };
  Iterable<String> get suggestions =>
      scores.keys.where((t) => scores[t]! < .75 && !edits.containsKey(t));
  void apply(Map event) {
    switch (event['kind']) {
      case 'ai':
        if (status == 'AI_DONE' && event['state'] != 'AI_DONE') return;
        model = event['model'];
        status = event['state'];
        scores = (event['scores'] as Map).map(
          (k, v) => MapEntry(k as String, (v as num).toDouble()),
        );
      case 'edit':
        edits[event['tag']] = event['yes'];
    }
  }
}

String searchText(
  String name,
  String type,
  DateTime date,
  Iterable<String> tags,
) {
  final words = <String>[
    name.isEmpty ? '∅' : name,
    name.split('.').last,
    type,
    type == 'video' ? 'video' : 'ảnh photo image',
    date.year.toString(),
    date.toIso8601String().split('T').first,
    '${date.day}/${date.month}/${date.year}',
  ];
  for (final tag in tags) {
    words.add(tag);
    words.add('tag:${fold(tag).replaceAll(' ', '~')}');
    words.addAll(taxonomy[tag]?.split('|') ?? []);
  }
  return ' ${fold(words.join(' '))} @${type == 'video' ? 'v' : 'p'}${dayCode(date)} ';
}

bool matchesQuery(String index, String query) => compileQuery(query)(index);

String dayCode(DateTime d) =>
    d.toIso8601String().substring(0, 10).replaceAll('-', '');
final _scopeSuffix = RegExp(r'(?:^| )@([apv])([0-9]{8})-([0-9]{8})$');
RegExpMatch? queryScope(String query) {
  final match = _scopeSuffix.firstMatch(query);
  if (match == null || (match[2] == '00000000' && match[3] == '99999999')) {
    return match;
  }
  final start = DateTime.tryParse(match[2]!),
      end = DateTime.tryParse(match[3]!);
  if (start == null ||
      end == null ||
      start.year < 1800 ||
      end.year > 2200 ||
      end.isBefore(start) ||
      dayCode(start) != match[2] ||
      dayCode(end) != match[3]) {
    return null;
  }
  return match;
}

String scopedQuery(String query, String media, DateTime? start, DateTime? end) {
  if (media == 'a' && start == null) return query;
  return '$query @$media${start == null ? '00000000' : dayCode(start)}-${end == null ? '99999999' : dayCode(end)}'
      .trim();
}

bool Function(String) compileQuery(String query) {
  final scope = queryScope(query);
  if (scope != null) {
    final textMatch = compileQuery(query.substring(0, scope.start));
    return (index) {
      if (index.length < 11 || index[index.length - 11] != '@') return false;
      final day = index.substring(index.length - 9, index.length - 1);
      return (scope[1] == 'a' || scope[1] == index[index.length - 10]) &&
          day.compareTo(scope[2]!) >= 0 &&
          day.compareTo(scope[3]!) <= 0 &&
          textMatch(index);
    };
  }
  final groups = <List<(String, bool, bool)>>[];
  for (final group in query.split('|')) {
    final terms = <(String, bool, bool)>[];
    for (final part in group.trim().split(RegExp(r'\s+'))) {
      final excluded = part.startsWith('-') && part.length > 1;
      final raw = excluded ? part.substring(1) : part;
      if ({'', 'ở', 'năm', 'và', 'and'}.contains(raw.toLowerCase())) continue;
      final exact = raw.startsWith('#');
      final term = exact
          ? 'tag:${fold(canonical(raw)).replaceAll(' ', '~')}'
          : fold(raw);
      terms.add((term, excluded, exact));
    }
    if (terms.isNotEmpty) groups.add(terms);
  }
  return (index) =>
      groups.isEmpty ||
      groups.any(
        (terms) => terms.every((entry) {
          final (term, negative, exact) = entry;
          final hit =
              index.contains(' $term ') ||
              (!exact &&
                  index.substring(0, index.indexOf(' ', 1)).contains(term));
          return negative ? !hit : hit;
        }),
      );
}
