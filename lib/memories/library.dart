import 'discovery.dart';
import '../intelligence/index.dart';
import '../learning/engine.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';
import '../catalog.dart';
import '../cloud_status.dart';
import '../people_index.dart';
import '../preview_cache.dart';
import '../smart_jobs.dart';
import '../smart_store.dart';
import '../sync.dart';
import '../tags.dart';
import 'engine.dart';
import 'database.dart';

Future<({int quality, int hash, Vector colors})> qualityOf(
  Uint8List raw,
) async {
  final codec = await ui.instantiateImageCodec(
    raw,
    targetHeight: 32,
    targetWidth: 32,
  );
  try {
    final frame = await codec.getNextFrame();
    try {
      final data = await frame.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      final raw = data!.buffer.asUint8List();
      final score = inspectFrame(raw);
      return (quality: score.quality, hash: score.hash, colors: colors(raw));
    } finally {
      frame.image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

Future<PeopleIndex?> peopleFor(String key) async {
  if (!Platform.isIOS) return null;
  final scope = fingerprint(key, 'people/device/v1');
  if (await prefs.getBool('people.enabled.$scope') != true) return null;
  const device = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  final secret = await device.read(key: 'people.key.$scope');
  if (secret == null) throw const FormatException();
  final index = PeopleIndex(
    Directory('${(await getApplicationSupportDirectory()).path}/people-$scope'),
    secret,
  );
  await index.loadGroups();
  return index;
}

class MemoryLibrary extends ChangeNotifier {
  final SmartStore store;
  final MemoryDb db;
  MemoryLibrary(this.store) : db = MemoryDb.open(store.dir, store.key);
  final frames = <String, FrameInfo>{};
  final features = <String, Vector>{};
  final edits = <String, Map<String, bool>>{};
  final assets = <String, AssetEntity>{};
  final remote = <String, String>{};
  final names = <String, String>{};
  final hidden = <String>{}, seen = <String>{};
  final ranges = <List<String>>[];
  final saved = <String, Map>{};
  LearningEngine learning = LearningEngine();
  Set<String> get likes => learning.likes;
  List<Story> stories = [], findings = [];
  bool showShelf = true,
      enabled = false,
      adjacent = false,
      notify = false,
      running = false,
      closed = false,
      ready = false;
  bool? reminderChoice;
  DateTime? nextReminder;
  int hour = 10, seconds = 3;
  String status = '';
  PreviewCache? cache;
  int epoch = 0;
  MemoryRules get rules => MemoryRules(
    enabled: enabled,
    hidden: hidden,
    ranges: ranges,
    learning: learning,
  );
  @override
  void dispose() {
    closed = true;
    epoch++;
    db.close();
    super.dispose();
  }

  void refresh() {
    if (!closed) notifyListeners();
  }

  Future<void> init() async {
    final p = await db.getRecord('preferences');
    if (closed) return;
    if (p != null) {
      showShelf = p['showShelf'] != false;
      enabled = p['enabled'] == true;
      adjacent = p['adjacent'] == true;
      notify = p['notify'] == true;
      reminderChoice = p['reminderChoice'] as bool?;
      if (reminderChoice == null &&
          !notify &&
          await db.getRecord('reminders') != null) {
        reminderChoice = false;
      }
      hour = p['hour'] ?? 10;
      seconds = p['seconds'] ?? 3;
      hidden.addAll(List<String>.from(p['hidden']));
      learning = LearningEngine.restore(p);
      seen.addAll(List<String>.from(p['seen']));
      ranges.addAll([for (final r in p['ranges']) List<String>.from(r)]);
      saved.addAll(Map<String, Map>.from(p['saved']));
    }
    ready = true;
    refresh();
    if (enabled) await scan();
  }

  Future<void> persist() async {
    await db.save('preferences', {
      'showShelf': showShelf,
      'enabled': enabled,
      'notify': notify,
      'reminderChoice': reminderChoice,
      'hour': hour,
      'seconds': seconds,
      'adjacent': adjacent,
      'hidden': hidden.toList(),
      'ranges': ranges,
      ...learning.encode(),
      'seen': seen.toList(),
      'saved': saved,
    });
  }

  Future<void> update() async {
    rebuild();
    refresh();
    await persist();
  }

  void rebuild() {
    if (!enabled) {
      stories = [];
      return;
    }
    final policy = rules;
    final automatic = compose(
      frames.values.toList(),
      DateTime.now(),
      policy,
      names: names,
      adjacent: adjacent,
    );
    stories = [];
    for (final e in saved.entries) {
      final kind = e.value['kind'];
      if (hidden.contains('s:${e.key}') ||
          hidden.contains('t:$kind') ||
          (kind == 'film' && hidden.contains('t:year')) ||
          (kind == 'soon' && hidden.contains('t:day')) ||
          hidden.contains('t:saved')) {
        continue;
      }
      final ids = List<String>.from(e.value['ids'])
          .where((id) => frames[id] != null && policy.allows(frames[id]!))
          .toList();
      if (discoveries.contains(kind) && ids.length != e.value['ids'].length) {
        continue;
      }
      if (ids.isNotEmpty &&
          (!{'person', 'growth'}.contains(kind) ||
              ids.length == e.value['ids'].length &&
                  names.containsKey(e.key.split(':').last))) {
        stories.add(Story(e.key, kind, e.value['title'], ids));
      }
    }
    stories.addAll(
      findings.where(
        (s) =>
            !saved.containsKey(s.id) &&
            !hidden.contains('s:${s.id}') &&
            !hidden.contains('t:${s.kind}') &&
            !(s.kind == 'film' && hidden.contains('t:year')) &&
            !(s.kind == 'soon' && hidden.contains('t:day')) &&
            s.ids.every(
              (id) => frames[id] != null && policy.allows(frames[id]!),
            ),
      ),
    );
    stories.addAll(automatic.where((s) => !saved.containsKey(s.id)));
  }

  Future<Uint8List?> image(String id, {bool large = false}) async {
    final asset = assets[id];
    if (!enabled ||
        asset == null ||
        frames[id] == null ||
        !rules.allows(frames[id]!)) {
      return null;
    }
    try {
      if (await asset.isLocallyAvailable()) {
        final data = await asset.thumbnailDataWithSize(
          ThumbnailSize.square(large ? 1280 : 420),
          quality: 88,
        );
        if (data != null) return data;
      }
    } catch (_) {}
    return remote[id] == null ? null : cache?.thumb(remote[id]!);
  }

  Future<void> scan() async {
    if (running || !enabled || closed) return;
    final run = ++epoch;
    bool stop() => closed || run != epoch || !enabled;
    running = true;
    status = 'Đang đọc thư viện…';
    refresh();
    try {
      final config = await selected();
      if (config != null) {
        cache = await PreviewCache.open(jsonDecode(config)['id'], store.key);
      }
      final people = await peopleFor(store.key);
      final flags = await prefs.getAll();
      final labels = <String, Labels>{};
      for (final e in await store.events()) {
        if (e['kind'] != 'rule') (labels[e['asset']] ??= Labels()).apply(e);
      }
      if (stop()) return;
      features.clear();
      edits.clear();
      findings = [];
      frames.clear();
      assets.clear();
      remote.clear();
      names.clear();
      stories = [];
      if (people != null) names.addAll(people.names);
      if (people == null && hidden.any((h) => h.startsWith('p:'))) {
        status = 'Cần mở Album Người để áp dụng bộ lọc riêng tư.';
        return;
      }
      final permission = await PhotoManager.getPermissionState(
        requestOption: const PermissionRequestOption(),
      );
      if (!permission.hasAccess) {
        status = 'Cần quyền truy cập Ảnh.';
        return;
      }
      final album = (await PhotoManager.getAssetPathList(
        onlyAll: true,
        filterOption: FilterOptionGroup(includeHiddenAssets: false),
      )).firstOrNull;
      if (album == null) {
        status = 'Chưa có ảnh.';
        return;
      }
      final total = await album.assetCountAsync;
      var count = 0;
      for (int page = 0; !stop(); page++) {
        final batch = await album.getAssetListPaged(page: page, size: 100);
        final writes = <String, Map>{};
        for (final a in batch) {
          if (stop()) return;
          count++;
          if (count % 10 == 1) {
            status = 'Đã đọc ${count - 1} / $total';
            refresh();
            final state = await visionStatus();
            if (state?['paused'] == true) {
              status = visionPauseReason(state);
              rebuild();
              return;
            }
          }
          if (a.isTrashed ||
              a.createDateSecond == null ||
              a.createDateSecond == 0) {
            continue;
          }
          final tag = assetTag(store.key, a),
              id = fingerprint(store.key, 'memory/asset/${a.id}');
          final rid =
              (flags['manifest.$tag'] ?? flags['restored.$tag']) as String?;
          if (rid != null && hidden.contains('r:$rid')) hidden.add('a:$id');
          final local = 'local-$tag';
          final tags = labels[rid]?.tags ?? labels[local]?.tags ?? {};
          if (tags.any({'ảnh_màn_hình', 'tài_liệu'}.contains)) continue;
          final groups = <String>{};
          if (people != null) {
            groups.addAll(await people.confirmedGroups(local));
            if (rid != null) groups.addAll(await people.confirmedGroups(rid));
          }
          final point = a.latLng;
          final place =
              point == null || point.latitude == 0 && point.longitude == 0
              ? null
              : '${point.latitude.toStringAsFixed(1)},${point.longitude.toStringAsFixed(1)}';
          final key = 'quality/2/$tag';
          var stats = await db.getRecord(key);
          if (stats == null) {
            try {
              final raw =
                  await localThumb(a) ??
                  (rid == null ? null : await cache?.thumb(rid));
              if (raw == null) continue;
              final score = await qualityOf(raw);
              stats = {
                'q': score.quality,
                'h': score.hash,
                'colors': score.colors,
              };
              writes[key] = stats;
            } catch (_) {
              continue;
            }
          }
          if (stop()) return;
          final f = FrameInfo(
            id,
            a.createDateTime,
            tags: tags,
            people: groups,
            favorite: a.isFavorite,
            place: place,
            quality: stats['q'],
            hash: stats['h'],
          );
          final label = labels[rid] ?? labels[local];
          edits[id] = {...?label?.edits};
          features[id] = {
            ...Map<String, double>.from(stats['colors']),
            ...?label?.scores,
          };
          frames[id] = f;
          assets[id] = a;
          if (rid != null) remote[id] = rid;
          if (writes.length >= 20) {
            await db.checkpoint(writes);
            writes.clear();
          }
        }
        if (writes.isNotEmpty && !stop()) await db.checkpoint(writes);
        if (batch.length < 100) break;
      }
      if (stop()) return;
      final result = await compute(discover, (
        frames: frames.values.toList(),
        now: DateTime.now(),
        rules: rules,
      ));
      if (stop()) return;
      findings = result;
      status = '';
      rebuild();
    } catch (_) {
      if (!stop()) {
        stories = [];
        status = 'Không đọc được chỉ mục. Hãy thử lại.';
      }
    } finally {
      running = false;
      refresh();
    }
  }
}
