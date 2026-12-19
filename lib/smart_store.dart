import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import 'backup.dart';
import 'kcv.dart';
import 'tags.dart';

export 'catalog.dart' show recordPath, recordKey;

/// Immutable changes. A local draft is bound to the verified catalog only
/// after upload, never to a Photos identifier on the remote side.
class SmartStore {
  final String key;
  final Directory dir;
  SmartStore(this.key, this.dir);
  static Future<SmartStore> open(String key) async {
    final dir = Directory(
      '${(await getApplicationSupportDirectory()).path}/${fingerprint(key, "smart/v1")}',
    );
    await dir.create(recursive: true);
    return SmartStore(key, dir);
  }

  File file(String id) => File('${dir.path}/$id');
  Future<void> write(String id, Uint8List data) async {
    final tmp = file('${newId()}.tmp');
    await tmp.writeAsBytes(data, flush: true);
    await tmp.rename(file(id).path);
  }

  Future<Map> read(String id, Uint8List data) async {
    final plain = await Kcv(recordKey(key, id), key).open(data);
    final m = jsonDecode(utf8.decode(plain)) as Map;
    if (m['v'] != 1 ||
        m['at'] is! int ||
        !{'edit', 'ai', 'rule'}.contains(m['kind'])) {
      throw const FormatException();
    }
    return m;
  }

  Future<List<Map>> events() async {
    final list = <Map>[];
    await for (final f in dir.list()) {
      final id = f.uri.pathSegments.last;
      if (f is! File || !RegExp(r'^[0-9a-f]{32}$').hasMatch(id)) continue;
      final e = await read(id, await f.readAsBytes());
      list.add({...e, 'event': id});
    }
    list.sort((a, b) {
      final cmp = (a['at'] as int).compareTo(b['at']);
      return cmp == 0 ? (a['event'] as String).compareTo(b['event']) : cmp;
    });
    return list;
  }

  Future<void> append(String asset, Map data, {bool local = false}) async {
    final id = newId();
    final m = {
      'v': 1,
      'at': DateTime.now().microsecondsSinceEpoch,
      'asset': asset,
      ...data,
    };
    final blob = await Kcv(recordKey(key, id), key).seal(recordBytes(m));
    await write(id, blob);
    if (!local) {
      await file('$id.pending').create();
    } else {
      await file('$asset.link').create();
    }
  }

  Future<void> edit(String asset, String name, bool yes) async {
    final tag = canonical(name);
    if (tag.isEmpty || tag.length > 80) throw const FormatException();
    await append(asset, {
      'kind': 'edit',
      'tag': tag,
      'yes': yes,
    }, local: asset.startsWith('local-'));
  }

  Future<void> bind(String local, String id) async {
    parseId(id);
    for (final event in await events()) {
      if (event['asset'] != local) continue;
      final old = event.remove('event');
      event.remove('asset');
      await append(id, event);
      await file(old).delete();
    }
  }

  Future<void> pull(Archive vault, Map<String, String> tree) async {
    if (vault.key != key) throw StateError('Vault changed');
    for (final path in tree.keys) {
      if (!path.startsWith('.kcv/records/')) continue;
      final id = path.split('/').last.split('.').first;
      if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(id) ||
          recordPath(id) != '/contents/$path') {
        continue;
      }
      final existing = file(id);
      if (await existing.exists() &&
          gitBlobSha(await existing.readAsBytes()) == tree[path]) {
        continue;
      }
      await vault.guard();
      final blob = await vault.git.request(recordPath(id));
      if (gitBlobSha(blob) != tree[path]) throw const FormatException();
      await read(id, blob);
      await write(id, blob);
    }
  }

  Future<void> flush(Archive vault, {int count = 12}) async {
    if (vault.key != key || vault.readOnly) throw StateError('Vault changed');
    await for (final f in dir.list()) {
      final name = f.uri.pathSegments.last;
      if (!RegExp(r'^[a-f0-9]{32}\.pending$').hasMatch(name)) continue;
      final id = name.substring(0, 32);
      final data = await read(id, await file(id).readAsBytes());
      parseId(data['asset']);
      // Allow only typed content, tag decisions and explicitly saved rules.
      final allowed = {
        'v',
        'at',
        'asset',
        'kind',
        ...switch (data['kind']) {
          'edit' => ['tag', 'yes'],
          'rule' => ['title', 'filter', 'hidden', 'deleted', 'exclude'],
          'ai' => ['model', 'scores', 'state'],
          _ => throw const FormatException(),
        },
      };
      if (data.keys.any((k) => !allowed.contains(k))) {
        throw const FormatException();
      }
      if (data['kind'] == 'ai' &&
          (data['scores'] as Map).keys.any((t) => !taxonomy.containsKey(t))) {
        throw const FormatException();
      }
      await vault.put(recordKey(key, id), recordPath(id), recordBytes(data));
      await f.delete();
      if (--count <= 0) break;
    }
  }

  Future<Map?> memo(String name) async {
    final id = fingerprint(key, 'memo/$name');
    try {
      return jsonDecode(
        utf8.decode(
          await Kcv(id, key).open(await file('$id.memo').readAsBytes()),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> remember(String name, Map data) async {
    final id = fingerprint(key, 'memo/$name');
    await write('$id.memo', await Kcv(id, key).seal(bytes(jsonEncode(data))));
  }
}

String visionPauseReason(Map? state) => switch (state?['reason']) {
  'thermal' => 'Máy đang nóng. Thử lại khi máy nguội.',
  'battery' => 'Pin dưới 15%. Hãy cắm sạc.',
  'background' => 'Mở ứng dụng để tiếp tục khi đang tiết kiệm pin.',
  _ => 'Không truy cập được Apple Vision.',
};
const vision = MethodChannel('kcv/vision');
Future<Map?> visionStatus() async {
  if (!Platform.isIOS) return null;
  try {
    return await vision.invokeMapMethod<String, dynamic>('status');
  } catch (_) {
    return null;
  }
}

Future<Map?> infer(
  SmartStore db,
  Uint8List? thumb, {
  bool force = false,
}) async {
  if (thumb == null || thumb.isEmpty) return null;
  final info = await visionStatus();
  if (info == null || info['paused'] == true) return null;
  final model = 'Vision/${info['revision']}/tags-1';
  final name = '$model/${sha256.convert(thumb)}';
  final existing = await db.memo(name);
  if (!force && existing != null) return existing;
  final raw = await vision.invokeMapMethod<String, double>('classify', thumb);
  if (raw == null) return null;
  final result = {
    'kind': 'ai',
    'model': model,
    'scores': classify(raw),
    'state': 'AI_DONE',
  };
  await db.remember(name, result);
  return result;
}
