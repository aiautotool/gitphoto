import 'smart_jobs.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'account.dart';
import 'backup.dart';
import 'github.dart';
import 'preview_cache.dart';
import 'sync.dart';
import 'takeout_zip.dart';

const documents = MethodChannel('kcv/takeout');
final googleStatus = ValueNotifier('');
bool googleOpen = false;
final googleRunning = ValueNotifier(false);
bool get googleBusy => googleRunning.value;
bool stopGoogle = false;
String signature(Map f) => jsonEncode([f['size'], f['parts']]);

Future<void> importGoogle({
  String? once,
  required int repo,
  bool automatic = false,
  bool background = false,
  bool Function()? cancelled,
}) async {
  if (googleBusy || (automatic && googleOpen)) return;
  final handle = ReceivePort();
  final client = http.Client();
  bool locked = false;
  bool changed = false;
  void report(String text) {
    googleStatus.value = text;
  }

  stopGoogle = false;
  googleRunning.value = true;
  try {
    final config = await store.read(key: 'auto');
    if (config == null || jsonDecode(config)['id'] != repo) {
      throw GitFailure('Hãy bật sao lưu cho đúng kho GitHub.');
    }
    final source = once ?? await store.read(key: 'takeout.$repo');
    if (source == null) return;
    final secret = await store.read(key: 'key.$repo');
    if (secret == null) throw GitFailure('Thiếu khóa kho.');
    Future<bool> active() async =>
        !stopGoogle &&
        cancelled?.call() != true &&
        await blockedReason(background: background) == null &&
        await store.read(key: 'auto') == config &&
        (once != null || await store.read(key: 'takeout.$repo') == source);
    if (!await active()) {
      if (!automatic) report('Hãy mở ứng dụng rồi thử nhập lại.');
      return;
    }
    locked = IsolateNameServer.registerPortWithName(handle.sendPort, task);
    if (!locked) {
      throw GitFailure('Đang sao lưu hoặc kiểm tra kho. Hãy thử lại sau.');
    }
    if (!background) await lease(true);
    report('Đang tìm bản xuất Google Photos…');
    final files = await documents.invokeListMethod<dynamic>('list', {
      'bookmark': source,
    });
    if (files == null || files.isEmpty) {
      throw GitFailure('Chưa thấy takeout-*.zip trong thư mục đã chọn.');
    }
    final pending = <String, String>{};
    for (final file in files) {
      final marker =
          'takeout.done.$repo.${fingerprint(secret, jsonEncode([file['name'], file['stamp']]))}';
      if (once != null || await prefs.getBool(marker) != true) {
        pending[file['name']] = marker;
      }
    }
    if (pending.isEmpty) {
      report('Đã kết nối thư mục · Không có ZIP mới');
      return;
    }
    final git = GitHub(
      jsonDecode(config)['repo'],
      await tokenFor(AccountApi(client)),
      client,
    )..identity = repo;
    final vault = Archive(git, secret, active)
      ..used = await prefs.getInt('used.$repo') ?? 0;
    await vault.guard();
    await vault.verifyRoot();
    final cache = await PreviewCache.open(repo, secret);
    final tree = await git.tree();
    final ids = catalogIds(tree);
    final known = <String, String>{};
    report('Đang đối chiếu với ${ids.length} bản sao…');
    for (final id in ids) {
      await vault.guard();
      final data = await cache.loadMetadata(vault, id);
      for (final f in data['files']) {
        known[signature(f)] = id;
      }
    }
    vault.cacheCatalog = (id, blob) async {
      await cache.write('m-$id.bin', blob);
      if (!ids.contains(id)) ids.insert(0, id);
      await cache.saveIndex(ids);
    };
    int oversized = 0, added = 0, duplicate = 0, missing = 0, group = 0;
    final previews = tree.keys.toSet();
    try {
      for (final entry in pending.entries) {
        await vault.guard();
        group++;
        report('Đang đọc ZIP $group / ${pending.length}…');
        final path = await documents.invokeMethod<String>('copy', {
          'bookmark': source,
          'name': entry.key,
        });
        if (path == null) throw const FileSystemException();
        try {
          await vault.guard();
          final cursor = 'cursor.priority3.${entry.value}';
          int index = once == null ? (await prefs.getInt(cursor) ?? 0) : 0;
          final offset = index;
          oversized += await readTakeout(path, (item, total) async {
            await vault.guard();
            report(
              'ZIP $group / ${pending.length} · Mục ${++index} / $total · $added mới · $duplicate trùng',
            );
            final file = File(item.path);
            Uint8List? previewBytes;
            final analysis = await beforeUpload(
              secret,
              () async => previewBytes = await filePreview(file, item.type),
            );
            final resource = await vault.resource(
              file,
              item.name,
              video: item.type == 'video',
            );
            final sig = signature(resource);
            var id = known[sig];
            if (id == null) {
              id = await vault.manifest({
                'v': 1,
                'created': item.created,
                'type': item.type,
                'source': 'google',
                'files': [resource],
              });
              known[sig] = id;
              added++;
              changed = true;
            } else {
              final actual = await vault.catalog(id);
              if (!(actual['files'] as List).any((f) => signature(f) == sig)) {
                throw const FormatException();
              }
              duplicate++;
            }
            if (analysis != null && known[sig] == id) {
              final data = await cache.metadata(id);
              if (data?['type'] != 'live') {
                await indexBackup(vault, id, analysis);
                await flushSmart(vault);
              }
            }
            final preview = previewPath(id);
            final short = preview.substring(10);
            if (!previews.contains(short)) {
              final meta = await cache.metadata(id);
              if (meta?['type'] == 'live') {
                await prefs.setInt(cursor, index);
                return;
              }
              final thumb = previewBytes ?? await filePreview(file, item.type);
              if (thumb != null && thumb.isNotEmpty) {
                await vault.put(
                  fingerprint(secret, 'preview/$id'),
                  preview,
                  thumb,
                );
                await cache.saveThumb(id, thumb);
                previews.add(short);
                changed = true;
              } else {
                missing++;
              }
            }
            await prefs.setInt(cursor, index);
          }, skip: offset);
          await vault.guard();
          await prefs.setBool(entry.value, true);
          await prefs.remove(cursor);
        } finally {
          await File(path).delete();
        }
      }
      await cache.trim();
      report(
        'Hoàn tất · $added mới · $duplicate trùng · $missing thiếu ảnh thu nhỏ${oversized == 0 ? "" : " · Bỏ qua $oversized tệp quá lớn"}',
      );
    } finally {
      await prefs.setInt('used.$repo', vault.used);
    }
  } on GitFailure catch (e) {
    report(
      stopGoogle
          ? 'Đã dừng nhập. Những mục đã xác minh vẫn còn trong kho.'
          : e.message,
    );
  } on PlatformException {
    report('Không đọc được nguồn. Mở Tệp, kiểm tra Drive hoặc chọn lại ZIP.');
  } on FormatException {
    report('Kiểm tra ZIP Google Photos và dữ liệu bên trong. Hãy thử lại.');
  } catch (_) {
    report(
      'Nhập bị gián đoạn. Kiểm tra mạng, dung lượng trống và tệp ZIP rồi thử lại.',
    );
  } finally {
    client.close();
    if (locked) {
      if (!background) await lease(false);
      IsolateNameServer.removePortNameMapping(task);
    }
    handle.close();
    googleRunning.value = false;
    if (changed) libraryChanged.value++;
  }
}
