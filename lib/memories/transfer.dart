import 'dart:convert';
import 'package:flutter/material.dart';
import '../backup.dart';
import '../cloud_status.dart';
import '../github.dart';
import '../kcv.dart';
import '../vault_design.dart';
import 'library.dart';
import 'engine.dart';
import 'reminders.dart';

String memoryPath(String id) =>
    '/contents/.kcv/memories/${id.substring(0, 2)}/$id.kcv';
String memoryKey(String key, String id) => fingerprint(key, 'memories/v1/$id');
String revision(String key, Map data) =>
    fingerprint(key, 'memories/revision/${jsonEncode(data)}');

Future<void> writeRevision(Archive archive, Map payload) async {
  final id = revision(archive.key, payload);
  await archive.put(
    memoryKey(archive.key, id),
    memoryPath(id),
    recordBytes(payload),
  );
}

Future<Map> readRevision(Archive archive, String id, String sha) async {
  parseId(id);
  final blob = await archive.git.request(memoryPath(id));
  if (gitBlobSha(blob) != sha) throw const FormatException();
  final data =
      jsonDecode(
            utf8.decode(
              await Kcv(memoryKey(archive.key, id), archive.key).open(blob),
            ),
          )
          as Map;
  if (data['v'] != 1 || revision(archive.key, data) != id) {
    throw const FormatException();
  }
  return data;
}

// Explicit, immutable snapshots. Conflicts retain both versions.
Future<String> transfer(MemoryLibrary m) async {
  int skipped = 0, received = 0, sent = 0;
  await withArchive((reader) async {
    if (reader.key != m.store.key || m.closed || !m.enabled) {
      throw const FormatException();
    }
    final tree = await reader.git.tree();
    final local = {for (final e in m.remote.entries) e.value: e.key};
    final changes = <String, Map>{};
    final payloads = <String, Map>{};
    for (final path in tree.keys.where((s) => s.startsWith('.kcv/memories/'))) {
      final id = path.split('/').last.split('.').first;
      if (id.length != 32 || memoryPath(id) != '/contents/$path') continue;
      await reader.guard();
      final data = await readRevision(reader, id, tree[path]!);
      if (data['block'] != null) {
        for (final rid in List<String>.from(data['block'])) {
          parseId(rid);
          m.hidden.add('r:$rid');
          if (local[rid] != null) m.hidden.add('a:${local[rid]}');
        }
        for (final r in data['ranges']) {
          final dates = List<String>.from(r);
          if (dates.length != 2) throw const FormatException();
          if (!m.ranges.any((v) => v.join() == dates.join())) {
            m.ranges.add(dates);
          }
        }
        for (final type in List<String>.from(data['types'])) {
          if (kinds.containsKey(type)) m.hidden.add('t:$type');
        }
      } else {
        changes[id] = data;
      }
    }
    for (final e in m.remote.entries) {
      if (m.hidden.contains('r:${e.value}')) m.hidden.add('a:${e.key}');
    }
    m.rebuild();
    await m.persist();
    m.refresh();
    await scheduleMemory(m);
    final block = <String>{
      for (final e in m.remote.entries)
        if (!m.rules.allows(m.frames[e.key]!)) e.value,
    }.toList()..sort();
    final types =
        m.hidden
            .where((s) => s.startsWith('t:'))
            .map((s) => s.substring(2))
            .toList()
          ..sort();
    if (block.isNotEmpty || m.ranges.isNotEmpty || types.isNotEmpty) {
      final data = {'v': 1, 'block': block, 'ranges': m.ranges, 'types': types};
      payloads[revision(reader.key, data)] = data;
    }
    for (final s in m.stories.where((s) => m.saved.containsKey(s.id))) {
      if ({'person', 'growth'}.contains(s.kind) ||
          !s.ids.every(m.remote.containsKey)) {
        skipped++;
        continue;
      }
      final data = {
        'v': 1,
        'title': s.title,
        'kind': s.kind,
        'ids': s.ids.map((id) => m.remote[id]!).toList(),
      };
      payloads[revision(reader.key, data)] = data;
    }
    for (final e in changes.entries) {
      final data = e.value;
      if (payloads.containsKey(e.key) ||
          m.saved.containsKey('copy:${e.key}') ||
          m.hidden.contains('s:copy:${e.key}')) {
        continue;
      }
      final refs = List<String>.from(data['ids']);
      if (!kinds.containsKey(data['kind']) ||
          data['title'] is! String ||
          refs.isEmpty ||
          refs.length > 30) {
        throw const FormatException();
      }
      if (!refs.every(local.containsKey)) {
        skipped++;
        continue;
      }
      final ids = refs.map((r) => local[r]!).toList();
      if (!ids.every((id) => m.rules.allows(m.frames[id]!))) continue;
      m.saved['copy:${e.key}'] = {
        'title': data['title'],
        'kind': data['kind'],
        'ids': ids,
      };
      received++;
    }
    await m.update();
    final writer = Archive(reader.git, reader.key, () async {
      if (m.closed || !m.enabled) return false;
      await reader.guard();
      return true;
    });
    await writer.verifyRoot();
    for (final e in payloads.entries) {
      if (tree.containsKey(memoryPath(e.key).substring(10))) continue;
      await writeRevision(writer, e.value);
      sent++;
    }
  });
  return 'Đã gửi $sent bản · Nhận $received · Bỏ qua $skipped';
}

class SyncStories extends StatefulWidget {
  final MemoryLibrary m;
  const SyncStories(this.m, {super.key});
  @override
  State<SyncStories> createState() => _SyncStoriesState();
}

class _SyncStoriesState extends State<SyncStories> {
  bool busy = false;
  String? status;
  Future<void> sync() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Đồng bộ kỷ niệm?'),
        content: const Text(
          'Chỉ đồng bộ bản đã lưu có đủ ảnh đã sao lưu và quy tắc ẩn, dưới dạng mã hóa. Nhóm Người ở lại trên máy. Các bản cũ vẫn còn trong GitHub. Quy tắc ẩn trên thiết bị khác được giữ khi hợp nhất.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Đồng bộ'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    try {
      status = await transfer(widget.m);
    } on GitFailure catch (e) {
      status = e.message;
    } catch (_) {
      status = 'Không thể đồng bộ. Kiểm tra kho và khóa.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => GroupBox([
    ListTile(
      leading: const Icon(Icons.cloud_sync_outlined),
      title: const Text('Đồng bộ bản đã lưu'),
      subtitle: busy
          ? const LinearProgressIndicator()
          : status == null
          ? null
          : Text(status!),
      onTap: busy || widget.m.running ? null : sync,
    ),
  ]);
}
