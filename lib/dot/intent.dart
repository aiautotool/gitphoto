import 'dart:convert';
import '../tags.dart';

enum Skill {
  search,
  count,
  album,
  backup,
  digest,
  remember,
  memory,
  schedule,
  recall,
  blocked,
  unknown,
}

class Request {
  final Skill skill;
  final String tag, media;
  final DateTime? from, to;
  const Request(
    this.skill, {
    this.tag = '',
    this.media = 'a',
    this.from,
    this.to,
  });
  String get query => scopedQuery(tag, media, from, to);
}

Request parseDot(String raw, DateTime now, [Request? prior]) {
  final text = fold(raw).replaceAll(RegExp(r'[?!.,]'), '').trim();
  bool has(String pattern) =>
      RegExp('(?:^| )(?:$pattern)(?: |\$)').hasMatch(text);
  if (has('xoa|delete|remove|key|khoa|upload|gui|send|reset|erase|format')) {
    return const Request(Skill.blocked);
  }
  if (has('sao luu|backup|backed up')) return const Request(Skill.backup);
  if (has('nho gi|what do you remember|tri nho')) {
    return const Request(Skill.memory);
  }
  if (has('hom nay co gi|daily digest|what is new|whats new|tong hop')) {
    return const Request(Skill.digest);
  }
  if (has('nhac|remind')) {
    return Request(
      has('moi chu nhat|every sunday') ? Skill.schedule : Skill.unknown,
    );
  }
  final remember = has('nho rang|toi thich|remember|i like');
  final album = has('tao album|create album|create an album|make an album');
  final count = has('bao nhieu|dem|how many|count');
  final recall = has('ngay nay nam ngoai|this day last year');
  final follow = has(
    'bo video|no video|without videos|chi lay|only|ket qua nay|these results|tu do|tu ket qua',
  );
  final last = has('nam ngoai|last year');
  final current = has('nam nay|this year');
  final year = last || recall
      ? now.year - 1
      : current
      ? now.year
      : int.tryParse(RegExp(r'\b(?:19|20)\d\d\b').firstMatch(text)?[0] ?? '');
  final today = has('hom nay|today');
  final explicit = has(
    'tim|show|find|search|anh|photos|pictures|video|videos|images',
  );
  if (!explicit &&
      !follow &&
      !album &&
      !count &&
      !remember &&
      !recall &&
      year == null &&
      !today) {
    return const Request(Skill.unknown);
  }
  final topic = text
      .replaceAll(
        RegExp(
          r'\b(ngay nay nam ngoai|this day last year|bo video ra|bo video|without videos|no video|tao album|create an album|create album|make an album|tu ket qua nay|ket qua nay|these results|tu do|chi lay|how many|bao nhieu|nam ngoai|nam nay|last year|this year|hom nay|nho rang|toi thich|i like|cho toi xem|tim|show|me|find|photos|pictures|images|of|from|in|today|only|remember|search|count|co|dem|anh|di|video|videos|nam|(?:19|20)\d\d)\b',
        ),
        ' ',
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final carry =
      topic.isEmpty &&
      (follow || album || year != null && !explicit || today && !explicit);
  if (follow && prior == null && topic.isEmpty) {
    return const Request(Skill.unknown);
  }
  final tag = topic.isEmpty
      ? (carry ? prior?.tag ?? '' : '')
      : aliases[topic] ?? topic;
  if ((album || remember) && tag.isEmpty && (!album || prior == null)) {
    return const Request(Skill.unknown);
  }
  final media = has('bo video|without videos|no video|chi anh|photos only')
      ? 'p'
      : has('video|videos')
      ? 'v'
      : carry
      ? prior?.media ?? 'a'
      : 'a';
  final day = recall
      ? DateTime(now.year - 1, now.month, now.day)
      : today
      ? DateTime(now.year, now.month, now.day)
      : null;
  if (recall && day!.month != now.month) return const Request(Skill.unknown);
  return Request(
    remember
        ? Skill.remember
        : album
        ? Skill.album
        : count
        ? Skill.count
        : recall
        ? Skill.recall
        : Skill.search,
    tag: tag,
    media: media,
    from:
        day ??
        (year != null
            ? DateTime(year)
            : carry
            ? prior?.from
            : null),
    to:
        day ??
        (year != null
            ? DateTime(year, 12, 31)
            : carry
            ? prior?.to
            : null),
  );
}

// Only expose shortcuts that resolve to their registered read-only skill.
final dotShortcuts = Map<String, String>.from(
  jsonDecode(r"""
{"backup":"Kiểm tra sao lưu","recall":"Ngày này năm ngoái","digest":"Hôm nay có gì mới?"}
"""),
);
Iterable<String> availableShortcuts(DateTime now) sync* {
  for (final entry in dotShortcuts.entries) {
    final skill = parseDot(entry.value, now).skill;
    if ({Skill.backup, Skill.recall, Skill.digest}.contains(skill) &&
        skill.name == entry.key) {
      yield entry.value;
    }
  }
}
