import 'package:flutter/services.dart';
import 'dart:convert';
import 'dart:io';
import 'backup.dart';
import 'github.dart';
import 'kcv.dart';

class PreviewCache {
  final Directory dir;
  final String key;
  PreviewCache(this.dir, this.key);
  static Future<PreviewCache> open(int repo, String key) async {
    final name = 'kcv-grid-$repo-${fingerprint(key, "cache")}';
    final old = Directory('${Directory.systemTemp.path}/$name');
    final root = Platform.isIOS
        ? await const MethodChannel(
            'kcv/conditions',
          ).invokeMethod<String>('cache')
        : null;
    final dir = root == null ? old : Directory('$root/$name');
    if (root != null && !await dir.exists() && await old.exists()) {
      try {
        await old.rename(dir.path);
      } on FileSystemException {
        /* Rebuild from GitHub. */
      }
    }
    await dir.create(recursive: true);
    return PreviewCache(dir, key);
  }

  File file(String name) => File('${dir.path}/$name');
  Future<void> write(String name, Uint8List data) async {
    final tmp = file('${newId()}.tmp');
    try {
      await tmp.writeAsBytes(data);
      await tmp.rename(file(name).path);
    } on FileSystemException {
      if (await tmp.exists()) await tmp.delete();
    }
  }

  Future<Uint8List?> read(String name) async {
    try {
      return await file(name).readAsBytes();
    } on FileSystemException {
      return null;
    }
  }

  Future<void> trim() async {
    var total = 0;
    final files = <File>[];
    await for (final f in dir.list()) {
      if (f is File && f.path.endsWith('.bin')) {
        total += await f.length();
        files.add(f);
      }
    }
    if (total < 64 * 1024 * 1024) return;
    files.sort((a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()));
    for (final f in files) {
      if (total <= 48 * 1024 * 1024) break;
      total -= await f.length();
      await f.delete();
    }
  }

  Future<List<String>> index() async {
    try {
      final blob = await read('index');
      if (blob == null) return [];
      final plain = await Kcv(fingerprint(key, 'cache/index'), key).open(blob);
      return (jsonDecode(utf8.decode(plain)) as List)
          .cast<String>()
          .where(RegExp(r'^[a-f0-9]{32}$').hasMatch)
          .toSet()
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveIndex(List<String> ids) async {
    await write(
      'index',
      await Kcv(
        fingerprint(key, 'cache/index'),
        key,
      ).seal(bytes(jsonEncode(ids))),
    );
  }

  Future<void> saveThumb(String id, Uint8List thumb) async {
    final blob = await Kcv(fingerprint(key, 'preview/$id'), key).seal(thumb);
    await write('t-$id.bin', blob);
  }

  Future<Uint8List?> thumb(String id) async {
    try {
      final b = await read('t-$id.bin');
      return b == null
          ? null
          : await Kcv(fingerprint(key, 'preview/$id'), key).open(b);
    } catch (_) {
      return null;
    }
  }

  Future<Map?> metadata(String id) async {
    try {
      final b = await read('m-$id.bin');
      return b == null ? null : await decodeManifest(key, id, b);
    } catch (_) {
      return null;
    }
  }

  Future<Map> loadMetadata(Archive vault, String id) async {
    final cached = await metadata(id);
    if (cached != null) return cached;
    final blob = await vault.git.request(catalogPath(id));
    final data = await vault.decodeCatalog(id, blob);
    await write('m-$id.bin', blob);
    return data;
  }

  Future<Uint8List> loadThumb(GitHub git, String id) async {
    final cached = await thumb(id);
    if (cached != null) return cached;
    final blob = await git.request(previewPath(id));
    final data = await Kcv(fingerprint(key, 'preview/$id'), key).open(blob);
    await write('t-$id.bin', blob);
    return data;
  }
}

Future<void> parallelGrid<T>(
  List<T> items,
  Future<void> Function(T) job, {
  int workers = 4,
}) async {
  var next = 0;
  Future<void> worker() async {
    while (next < items.length) {
      final i = next++;
      await job(items[i]);
    }
  }

  await Future.wait(List.generate(workers, (_) => worker()));
}

Future<Uint8List?> filePreview(File file, String type) async {
  if (!Platform.isIOS) return null;
  return const MethodChannel(
    'kcv/photos',
  ).invokeMethod<Uint8List>('filePreview', {'path': file.path, 'type': type});
}
