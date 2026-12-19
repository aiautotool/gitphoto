import 'security/key_ring.dart';
import 'device_plan.dart';
import 'smart_store.dart';
import 'smart_jobs.dart';
import 'takeout.dart';
import 'package:flutter/services.dart';
import 'preview_cache.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:photo_manager/photo_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import 'account.dart';
import 'github.dart';
import 'backup.dart';

const store = FlutterSecureStorage(
  iOptions: IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  ),
);
final journal = KeyJournal(
  (s) => store.read(key: s),
  (s, v) => store.write(key: s, value: v),
  (s) => store.delete(key: s),
);
const task = 'com.example.kctVault.backup';
final prefs = SharedPreferencesAsync();
Future<void> saveAuth(Map auth) async {
  if (auth['access_token'] == null) throw GitFailure('Vui lòng đăng nhập lại.');
  await store.write(
    key: 'oauth',
    value: jsonEncode({
      'access_token': auth['access_token'],
      'refresh_token': auth['refresh_token'],
      'until': auth['expires_in'] == null
          ? null
          : DateTime.now().millisecondsSinceEpoch +
                1000 * (auth['expires_in'] as int),
    }),
  );
}

Future<String> tokenFor(AccountApi api) async {
  final auth = jsonDecode(await store.read(key: 'oauth') ?? '{}');
  if (auth['access_token'] == null) throw GitFailure('Hãy đăng nhập GitHub.');
  if (auth['until'] != null &&
      auth['until'] < DateTime.now().millisecondsSinceEpoch + 120000) {
    if (auth['refresh_token'] == null) {
      throw GitFailure('Vui lòng đăng nhập lại.');
    }
    final fresh = await api.exchange({
      'grant_type': 'refresh_token',
      'refresh_token': auth['refresh_token'],
    });
    await saveAuth(fresh);
    return fresh['access_token'];
  }
  return auth['access_token'];
}

const backgroundChannel = MethodChannel('kcv/conditions');
const processingTask = 'com.example.kctVault.processing';

Future<void> lease(bool begin) async {
  if (!Platform.isIOS) return;
  try {
    await backgroundChannel.invokeMethod<void>(begin ? 'begin' : 'end');
  } on PlatformException {
    /* iOS may decline extra time. */
  }
}

Future<bool> queueProcessing() async {
  if (!Platform.isIOS) return true;
  if (await store.read(key: 'auto') == null) return false;
  return await backgroundChannel.invokeMethod<bool>(
        'schedule',
        await prefs.getBool('bgPower') ?? false,
      ) ??
      false;
}

Future<String?> blockedReason({required bool background}) async {
  if (!Platform.isIOS ||
      (!background &&
          WidgetsBinding.instance.lifecycleState ==
              AppLifecycleState.resumed)) {
    return null;
  }
  final wifi = await prefs.getBool('bgWifi') ?? true;
  final power = await prefs.getBool('bgPower') ?? false;
  if (!wifi && !power) return null;
  final state = await backgroundChannel.invokeMapMethod<String, bool>('check');
  if (eligible(state, wifi: wifi, power: power)) return null;
  return wifi && state?['wifi'] != true ? 'Đang chờ Wi-Fi' : 'Đang chờ cắm sạc';
}

Future<void> recordRun(String message) async {
  final time = DateTime.now().toString().substring(0, 16);
  await prefs.setString('lastBackground', '$time · $message');
}

@pragma('vm:entry-point')
void dispatcher() {
  Workmanager().executeTask((name, input) async {
    WidgetsFlutterBinding.ensureInitialized();
    if (!Platform.isIOS) return syncLibrary((_) {}, background: true);
    try {
      final config = await store.read(key: 'auto');
      if (config == null) return true;
      await queueProcessing();
      final wait = await blockedReason(background: true);
      if (wait != null) {
        await recordRun(wait);
        return true;
      }
      final id = jsonDecode(config)['id'] as int;
      final takeout =
          name == processingTask &&
          await store.read(key: 'takeout.$id') != null;
      final googleFirst =
          takeout && (await prefs.getBool('googleFirst') ?? true);
      if (takeout) await prefs.setBool('googleFirst', !googleFirst);
      Future<void> google() async {
        await recordRun('Bắt đầu kiểm tra Takeout');
        await importGoogle(repo: id, automatic: true, background: true);
        await recordRun(googleStatus.value);
      }

      if (googleFirst) await google();
      await recordRun('Bắt đầu quét ảnh iPhone');
      String result = 'Có lượt sao lưu khác đang chạy';
      final ok = await syncLibrary((s) => result = s, background: true);
      await recordRun(result);
      if (takeout && !googleFirst) await google();
      if (takeout) await recordRun('$result · Takeout: ${googleStatus.value}');
      return ok;
    } catch (_) {
      await recordRun('Gián đoạn. Kiểm tra quyền, mạng và nguồn ảnh.');
      return false;
    }
  });
}

Future<void> schedule() async {
  await Workmanager().initialize(dispatcher);
  if (Platform.isIOS) await queueProcessing();
  await Workmanager().registerPeriodicTask(
    task,
    task,
    frequency: const Duration(minutes: 15),
  );
}

bool eligible(Map? state, {required bool wifi, required bool power}) =>
    (!wifi || state?['wifi'] == true) && (!power || state?['power'] == true);

Future<bool> syncLibrary(
  void Function(String) report, {
  bool background = false,
}) async {
  final port = ReceivePort();
  if (!IsolateNameServer.registerPortWithName(port.sendPort, task)) {
    port.close();
    return false;
  }
  final client = http.Client();
  try {
    final config = await store.read(key: 'auto');
    if (config == null) return true;
    if (!background) await lease(true);
    Future<bool> allowed() async {
      final wait = await blockedReason(background: background);
      if (wait != null) report(wait);
      return wait == null;
    }

    if (!await allowed()) return true;
    final settings = jsonDecode(config);
    final repo = settings['repo'] as String;
    final identity = settings['id'] as int;
    final key = await journal.load(identity);
    if (key == null) throw GitFailure('Thiếu khóa khôi phục.');
    final perm = await PhotoManager.getPermissionState(
      requestOption: const PermissionRequestOption(),
    );
    final git = GitHub(repo, await tokenFor(AccountApi(client)), client)
      ..identity = identity;
    Future<bool> active() async =>
        await store.read(key: 'auto') == config && await allowed();
    final vault = Archive(git, key, active);
    await vault.verifyRoot();
    vault.used = await prefs.getInt('used.$identity') ?? 0;
    await flushSmart(vault);
    await prefs.setInt('used.$identity', vault.used);
    if (!perm.hasAccess) throw GitFailure('Cần quyền truy cập Ảnh.');
    final all = await PhotoManager.getAssetPathList(onlyAll: true);
    if (all.isEmpty) {
      report('Không có ảnh được cấp quyền.');
      return true;
    }
    final album = all.first;
    report('Đang lập danh sách ưu tiên theo ngày và dung lượng…');
    vault.cacheCatalog = (id, blob) async {
      final cache = await PreviewCache.open(identity, key);
      await cache.write('m-$id.bin', blob);
      final ids = await cache.index();
      await cache.saveIndex([id, ...ids.where((other) => other != id)]);
    };
    int count = 0, failed = 0;
    Map<String, String>? tree;
    int repairs = 0, jobs = 0;
    final autoAi = await prefs.getBool(optInKey(key)) == true;
    final previous = await prefs.getAll();
    final plan = await DevicePlan.scan(
      album,
      (a) => assetTag(key, a),
      previous,
      guard: vault.guard,
      stopped: () => false,
    );
    final total = plan.total;
    count = plan.saved.length;
    await for (final item in plan.ordered(
      stopped: () => false,
      guard: vault.guard,
    )) {
      final a = item.asset, tag = item.tag;
      await vault.guard();
      report(
        'Đã xác minh $count / $total · Đang sao lưu ${a.type == AssetType.video ? "video" : "ảnh"}',
      );
      try {
        failedTags.remove(tag);
        progress.value = (tag, CloudState.uploading);
        final analysis = await beforeUpload(key, () => localThumb(a));
        await vault.guard();
        final manifestId = await processAsset(vault, a);
        await indexBackup(vault, manifestId, analysis, local: tag);
        if (analysis?['state'] == 'AI_DONE') {
          await prefs.setBool('ai1.$tag', true);
        }
        await prefs.setString('manifest.$tag', manifestId);
        await prefs.setBool(tag, true);
        progress.value = (tag, CloudState.saved);
        count++;

        try {
          await savePreview(vault, a, manifestId, tag);
          if (analysis != null) await flushSmart(vault);
        } on GitFailure {
          rethrow;
        } catch (_) {
          /* Optional preview. Originals are independently verified. */
        }
      } on FileSystemException {
        failedTags.add(tag);
        progress.value = (tag, CloudState.failed);
        failed++;
      } catch (_) {
        if (await prefs.getBool(tag) != true) {
          failedTags.add(tag);
          progress.value = (tag, CloudState.failed);
        }
        rethrow;
      } finally {
        await prefs.setInt('used.$identity', vault.used);
      }
    }
    // Optional maintenance follows original uploads.
    for (final entry in plan.saved.entries) {
      final a = entry.value, tag = entry.key;
      final oldId = previous['manifest.$tag'];
      if (autoAi &&
          oldId is String &&
          jobs < (background ? 1 : 5) &&
          previous['ai1.$tag'] != true &&
          (previous['tries.$tag'] as int? ?? 0) < 3) {
        await vault.guard();
        jobs++;
        final result = await beforeUpload(key, () => localThumb(a));
        if (result?['state'] == 'AI_DONE') {
          await indexBackup(vault, oldId, result, local: tag);
          await prefs.setBool('ai1.$tag', true);
        } else if (result != null &&
            (await visionStatus())?['paused'] == false) {
          await prefs.setInt(
            'tries.$tag',
            (previous['tries.$tag'] as int? ?? 0) + 1,
          );
        }
      }
      if (repairs < (background ? 1 : 10) && previous['thumb.$tag'] != true) {
        await vault.guard();
        try {
          tree ??= await git.tree();
          final known = await prefs.getString('manifest.$tag');
          if (known == null &&
              (!await a.isLocallyAvailable(isOrigin: true) ||
                  (a.isLivePhoto &&
                      !await a.isLocallyAvailable(
                        isOrigin: true,
                        withSubtype: true,
                      )))) {
            continue;
          }
          final id = known ?? await processAsset(_LocalDigest(vault), a);
          if (!tree.containsKey(catalogPath(id).substring(10))) {
            continue;
          }
          await prefs.setString('manifest.$tag', id);
          if (tree.containsKey(previewPath(id).substring(10))) {
            await prefs.setBool('thumb.$tag', true);
          } else {
            repairs++;
            report('Đang bổ sung ảnh thu nhỏ · $repairs');
            await savePreview(vault, a, id, tag);
            await prefs.setInt('used.$identity', vault.used);
          }
        } on GitFailure {
          rethrow;
        } catch (_) {
          continue;
        }
      }
    }
    if (jobs > 0) {
      await flushSmart(vault);
      await prefs.setInt('used.$identity', vault.used);
    }
    report(
      'Đã xác minh $count / $total mục${failed == 0 ? "" : " · $failed mục chưa thể sao lưu"}',
    );
    return failed == 0;
  } on GitFailure catch (e) {
    report(e.message);
    return false;
  } catch (_) {
    report('Đồng bộ gián đoạn. Kiểm tra mạng, iCloud và quyền GitHub.');
    return false;
  } finally {
    if (!background) await lease(false);
    client.close();
    IsolateNameServer.removePortNameMapping(task);
    port.close();
  }
}

enum CloudState { unknown, pending, uploading, saved, failed }

final failedTags = <String>{};
final progress = ValueNotifier<(String, CloudState)>(('', CloudState.unknown));
final libraryChanged = ValueNotifier<int>(0);
String assetTag(String key, AssetEntity a) => fingerprint(
  key,
  'local/${a.id}/${a.modifiedDateTime.millisecondsSinceEpoch}',
);
Future<String> processAsset(Archive vault, AssetEntity a) async {
  final file = await a.originFile;
  if (file == null) throw const FileSystemException();
  final files = [
    await vault.resource(
      file,
      await a.titleAsync,
      video: a.type == AssetType.video,
    ),
  ];
  if (a.isLivePhoto) {
    final paired = await a.originFileWithSubtype;
    if (paired == null || paired.path == file.path) {
      throw const FileSystemException();
    }
    files.add(
      await vault.resource(paired, await a.titleAsyncWithSubtype, video: true),
    );
  }
  return vault.manifest({
    'v': 1,
    'created': a.createDateTime.toUtc().toIso8601String(),
    'type': a.isLivePhoto ? 'live' : a.type.name,
    'files': files,
  });
}

// Recreate the exact manifest ID locally for backups made before 0.4.1.
// Never download or re-upload original files for preview repair.
class _LocalDigest extends Archive {
  _LocalDigest(Archive vault)
    : super(vault.git, vault.key, vault.active, readOnly: true);
  @override
  Future<void> put(String id, String path, Uint8List plain) async {
    await guard();
  }
}

Future<void> savePreview(
  Archive vault,
  AssetEntity a,
  String id,
  String tag,
) async {
  final thumb = await a.thumbnailDataWithSize(
    const ThumbnailSize.square(320),
    quality: 80,
  );
  if (thumb == null || thumb.isEmpty) return;
  final cache = await PreviewCache.open(vault.git.identity!, vault.key);
  await cache.saveThumb(id, thumb);
  await vault.put(
    fingerprint(vault.key, 'preview/$id'),
    previewPath(id),
    thumb,
  );
  await prefs.setBool('thumb.$tag', true);
}
