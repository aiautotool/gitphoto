import 'dart:async';
import 'package:photo_manager/photo_manager.dart';
import 'upload_priority.dart';

typedef PlannedAsset = ({String tag, AssetEntity asset, int bytes});
final _sizes = <String, Future<int>>{};
Future<int> _measure(AssetEntity asset) async {
  try {
    final n = await asset.fileSize.timeout(const Duration(seconds: 3));
    return n > 0 ? n : 0;
  } catch (_) {
    return 0;
  }
}

Future<int> _size(String tag, AssetEntity asset) async {
  final job = _sizes.putIfAbsent(tag, () => _measure(asset));
  final n = await job;
  if (n == 0 && identical(_sizes[tag], job)) _sizes.remove(tag);
  while (_sizes.length > 4096) {
    _sizes.remove(_sizes.keys.first);
  }
  return n;
}

// Measure pending assets across the whole library before assigning ranks.
class DevicePlan {
  final saved = <String, AssetEntity>{};
  final pending = <String, AssetEntity>{};
  int get total => saved.length + pending.length;
  static Future<DevicePlan> scan(
    AssetPathEntity album,
    String Function(AssetEntity) tagOf,
    Map flags, {
    required bool Function() stopped,
    Future<void> Function()? guard,
  }) async {
    final plan = DevicePlan();
    final seen = <String>{};
    for (int page = 0; !stopped(); page++) {
      if (page % 4 == 0 && guard != null) await guard();
      final batch = await album.getAssetListPaged(page: page, size: 240);
      for (final asset in batch) {
        final tag = tagOf(asset);
        if (!seen.add(tag)) continue;
        if (flags[tag] == true) {
          plan.saved[tag] = asset;
          continue;
        }
        plan.pending[tag] = asset;
      }
      if (batch.length < 240) break;
    }
    return plan;
  }

  Stream<PlannedAsset> ordered({
    required bool Function() stopped,
    Future<int> Function(String, AssetEntity) measure = _size,
    Future<void> Function()? guard,
  }) async* {
    final entries = pending.entries.toList();
    final sorted = <PlannedAsset>[];
    for (int i = 0; i < entries.length; i += 6) {
      if (stopped()) return;
      if (i > 0 && i % 120 == 0 && guard != null) await guard();
      sorted.addAll(
        await Future.wait(
          entries
              .skip(i)
              .take(6)
              .map(
                (e) async => (
                  tag: e.key,
                  asset: e.value,
                  bytes: await measure(e.key, e.value),
                ),
              ),
        ),
      );
    }
    UploadPriority priority(PlannedAsset p) =>
        UploadPriority(p.asset.createDateTime, p.bytes, p.asset.id);
    sorted.sort((a, b) => priority(a).compareTo(priority(b)));
    for (final item in sorted) {
      if (stopped()) return;
      yield item;
    }
  }
}
