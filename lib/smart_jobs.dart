import 'dart:async';
import 'package:photo_manager/photo_manager.dart';
import 'package:flutter/foundation.dart';
import 'backup.dart';
import 'smart_store.dart';
import 'sync.dart';

String optInKey(String key) => fingerprint(key, 'preferences/vision-auto');
final aiProgress = ValueNotifier('');
Future<Uint8List?> localThumb(AssetEntity a) async {
  if (!await a.isLocallyAvailable()) return null;
  return a.thumbnailDataWithSize(const ThumbnailSize.square(320), quality: 80);
}

Future<Map?> beforeUpload(
  String key,
  Future<Uint8List?> Function() preview,
) async {
  try {
    if (await prefs.getBool(optInKey(key)) != true) return null;
    aiProgress.value = 'Đang phân tích trên thiết bị';
    final db = await SmartStore.open(key);
    final result = await (() async => infer(
      db,
      await preview(),
    ))().timeout(const Duration(seconds: 3));
    if (await prefs.getBool(optInKey(key)) != true) return null;
    if (result != null) return result;
  } catch (_) {
    /* Retried from the verified preview. */
  } finally {
    aiProgress.value = '';
  }
  return {'kind': 'ai', 'state': 'AI_PENDING', 'model': '', 'scores': {}};
}

Future<void> indexBackup(
  Archive vault,
  String id,
  Map? result, {
  String? local,
}) async {
  try {
    final db = await SmartStore.open(vault.key);
    if (local != null && await db.file('local-$local.link').exists()) {
      await db.bind('local-$local', id);
      await db.file('local-$local.link').delete();
    }
    if (result == null) return;
    final memo = await db.memo('state/$id');
    if (memo?['state'] == 'AI_DONE' &&
        (result['state'] != 'AI_DONE' || memo?['model'] == result['model'])) {
      return;
    }
    if (memo?['state'] == result['state'] &&
        memo?['model'] == result['model']) {
      return;
    }
    await db.append(id, result);
    await db.remember('state/$id', {
      'state': result['state'],
      'model': result['model'],
    });
  } catch (_) {
    aiProgress.value = 'Chưa lưu được chỉ mục. Có thể phân tích lại.';
  }
}

Future<void> flushSmart(Archive vault) async {
  try {
    final db = await SmartStore.open(vault.key);
    await db.flush(vault);
  } catch (_) {
    aiProgress.value = 'Còn nhãn chờ đồng bộ mã hóa.';
  }
}
