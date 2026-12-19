import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/dot/intent.dart';
import 'package:kct_vault/tags.dart';

void main() {
  final now = DateTime(2026, 12, 19);
  test('Dot retains topic and date in follow ups and album', () {
    final a = parseDot('Tìm ảnh đi biển', now);
    final b = parseDot('Chỉ lấy năm ngoái', now, a);
    final c = parseDot('Bỏ video ra', now, b);
    final d = parseDot('Tạo album từ kết quả này', now, c);
    expect(d.skill, Skill.album);
    expect(d.query, 'biển @p20250101-20251231');
    expect(
      matchesQuery(searchText('x', 'video', DateTime(2025), ['biển']), d.query),
      false,
    );
    expect(
      matchesQuery(searchText('x', 'image', DateTime(2025), ['biển']), d.query),
      true,
    );
  });
  test('offline intents and refusal', () {
    expect(parseDot('How many photos of cats last year?', now).tag, 'mèo');
    expect(parseDot('Nhớ rằng tôi thích ảnh biển', now).tag, 'biển');
    expect(parseDot('xóa ảnh hôm nay', now).skill, Skill.blocked);
    expect(parseDot('Bỏ video', now).skill, Skill.unknown);
    expect(
      parseDot('Nhắc tôi xem ảnh mỗi chủ nhật', now).skill,
      Skill.schedule,
    );
    expect(parseDot('Ảnh đã sao lưu hết chưa?', now).skill, Skill.backup);
    expect(parseDot('thời tiết', now).skill, Skill.unknown);
  });
}
