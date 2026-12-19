import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'github.dart';
import 'kcv.dart';

import 'catalog.dart';
export 'catalog.dart';

Future<Uint8List?> readMaybe(GitHub git, String path) async {
  try {
    return await git.request(path);
  } on GitFailure catch (e) {
    if (e.status == 404) return null;
    rethrow;
  }
}

class Archive {
  final GitHub git;
  final String key;
  final Future<bool> Function() active;
  final bool readOnly;
  Map<String, String>? snapshot;
  final verifiedPaths = <String>{};
  void confirmBlob(String path, Uint8List blob) {
    if (snapshot == null) return;
    final name = path.substring('/contents/'.length);
    final digest = gitBlobSha(blob);
    if (snapshot![name] != digest) {
      throw GitFailure(
        'Kho đã thay đổi trong lúc kiểm tra. Vui lòng quét lại.',
      );
    }
    verifiedPaths.add(name);
  }

  Future<void> confirmSnapshot() async {
    await guard();
    final latest = await git.tree();
    if (snapshot == null ||
        verifiedPaths.isEmpty ||
        verifiedPaths.any((p) => latest[p] != snapshot![p])) {
      throw GitFailure('Bản sao GitHub vừa thay đổi. Không xóa ảnh.');
    }
  }

  Archive(this.git, this.key, this.active, {this.readOnly = false});
  Future<void> Function(String, Uint8List)? cacheCatalog;
  int used = 0;
  Future<void> guard() async {
    if (!await active()) throw GitFailure('Đã tạm dừng.');
  }

  Future<void> verifyRoot({bool create = false}) async {
    if (readOnly && create) throw StateError("read only");
    await git.check(!readOnly);
    final marker = bytes('KCT Vault 1/${git.identity}');
    final old = await readMaybe(git, rootPath);
    if (old == null && !create) {
      throw GitFailure('Không tìm thấy khóa xác minh của kho. Đã dừng.');
    }
    if (old != null) {
      confirmBlob(rootPath, old);
      try {
        if (utf8.decode(await Kcv(rootId, key).open(old)) !=
            utf8.decode(marker)) {
          throw FormatException();
        }
      } catch (_) {
        throw GitFailure('Khóa khôi phục không khớp hoặc kho bị hỏng.');
      }
      // A V1 root alone cannot validate the independent V2 content key.
      if (old[4] == 1) {
        final id = fingerprint(key, 'keycheck/v2');
        final path = git.path(id);
        final check = await readMaybe(git, path);
        if (check != null) {
          confirmBlob(path, check);
          if (!key.startsWith('v2:')) {
            throw GitFailure('Kho đã nâng cấp. Hãy nhập gói khóa V2.');
          }
          try {
            if (check.length < 5 ||
                check[4] != 2 ||
                !await matches(id, key, check, bytes('KCV2'))) {
              throw GitFailure('Gói khóa không khớp.');
            }
          } catch (_) {
            throw GitFailure(
              'Kho đã có khóa V2 khác. Nhập gói V2 đã lưu trên thiết bị đầu tiên.',
            );
          }
        } else if (!readOnly && key.startsWith('v2:')) {
          await put(id, path, bytes('KCV2'));
        }
      }
    } else {
      await put(rootId, rootPath, marker);
    }
  }

  Future<void> put(String id, String path, Uint8List plain) async {
    await guard();
    await git.check(!readOnly);
    final apiSize = (git.size ?? 0) * 1024;
    if (apiSize > used) used = apiSize;
    var remote = await readMaybe(git, path);
    final secret = key;
    if (remote == null) {
      if (readOnly) {
        throw GitFailure(
          'Thiếu dữ liệu trên GitHub. Giữ nguyên bản trên máy.',
          404,
        );
      }
      final encoded = await Isolate.run(
        () => SealedUpload.create(Kcv(id, secret), plain),
      );
      await guard();
      await git.request(path, sealed: encoded);
      used += plain.length + (secret.startsWith("v2:") ? envelopeOverhead : 44);
      await git.check(false);
      remote = await git.request(path);
    }
    final blob = remote;
    confirmBlob(path, blob);
    final valid = await Isolate.run(() => matches(id, secret, blob, plain));
    if (!valid) throw GitFailure('Xác minh nội dung thất bại.');
    if (cacheCatalog != null && path == catalogPath(id)) {
      try {
        await cacheCatalog!(id, blob);
      } catch (_) {
        /* Cache failure cannot invalidate verified cloud data. */
      }
    }
  }

  Future<Map> resource(File file, String name, {bool video = false}) async {
    final size = await file.length();
    if (size == 0) throw const FileSystemException();
    if (readOnly
        ? size > (video ? maxVideoBytes : maxRestoreBytes)
        : exceedsUploadLimit(size, video: video)) {
      throw const FileSystemException('over-limit');
    }
    final reader = await file.open();
    final parts = <String>[];
    try {
      final count = partCount(size);
      for (int i = 0; i < count; i++) {
        await guard();
        final chunk = Uint8List(partSize(size, i));
        int offset = 0;
        while (offset < chunk.length) {
          final n = await reader.readInto(chunk, offset);
          if (n == 0) {
            throw const FileSystemException('Unexpected end of media');
          }
          offset += n;
        }
        final secret = key;
        final id = await Isolate.run(() => chunkId(secret, chunk));
        await put(id, git.path(id), chunk);
        parts.add(id);
      }
      if (await reader.position() != size || await file.length() != size) {
        throw const FileSystemException();
      }
    } finally {
      await reader.close();
    }
    return {'name': name, 'size': size, 'parts': parts};
  }

  Future<String> manifest(Map data) async {
    final content = bytes(jsonEncode(data));
    final id = fingerprint(key, 'manifest/${sha256.convert(content)}');
    await put(
      id,
      '/contents/.kcv/catalog/${id.substring(0, 2)}/$id.kcv',
      content,
    );
    return id;
  }

  Future<Map> catalog(String id) async {
    parseId(id);
    await guard();
    await git.check(false);
    final path = catalogPath(id);
    final blob = await git.request(path);
    confirmBlob(path, blob);
    return decodeCatalog(id, blob);
  }

  Future<Map> decodeCatalog(String id, Uint8List blob) async {
    return decodeManifest(key, id, blob);
  }

  Future<int> audit(String id) async {
    final data = await catalog(id);
    int total = 0;
    final files = data['files'] as List;
    for (int i = 0; i < files.length; i++) {
      final file = files[i] as Map;
      await _readResource(
        file,
        null,
        data['type'] == 'video' || (data['type'] == 'live' && i == 1),
      );
      total += file['size'] as int;
    }
    return total;
  }

  Future<void> restoreFile(
    Map resource,
    File out, {
    bool video = false,
    void Function(int, int)? onProgress,
  }) async {
    // Never expose a partially decrypted file or truncate a previous restore.
    final temp = File('${out.path}.${newId()}.partial');
    try {
      await _readResource(resource, temp, video, onProgress: onProgress);
      await guard();
      await temp.rename(out.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  Future<void> _readResource(
    Map resource,
    File? out,
    bool video, {
    void Function(int, int)? onProgress,
  }) async {
    final length = resource['size'] as int;
    final parts = resource['parts'] as List;
    if ((!video && length > maxRestoreBytes) ||
        parts.length != partCount(length)) {
      throw const FormatException();
    }
    for (final id in parts) {
      parseId(id);
    }
    final writer = await out?.open(mode: FileMode.write);
    try {
      for (int i = 0; i < parts.length; i++) {
        await guard();
        final String id = parts[i];
        final blob = await git.download(id);
        confirmBlob(git.path(id), blob);
        final secret = key;
        final plain = await Isolate.run(() => decodePart(id, secret, blob));
        if (plain.length != partSize(length, i)) throw const FormatException();
        await writer?.writeFrom(plain);
        onProgress?.call(i * limit + plain.length, length);
      }
      if (writer != null && await writer.position() != length) {
        throw const FormatException();
      }
    } finally {
      await writer?.close();
    }
  }
}

String chunkId(String key, Uint8List data) =>
    fingerprint(key, 'chunk/${sha256.convert(data)}');
Future<bool> matches(
  String id,
  String key,
  Uint8List blob,
  Uint8List plain,
) async =>
    sha256.convert(await Kcv(id, key).open(blob)) == sha256.convert(plain);

Future<Uint8List> decodePart(String id, String secret, Uint8List blob) async {
  final plain = await Kcv(id, secret).open(blob);
  if (chunkId(secret, plain) != id) throw FormatException();
  return plain;
}
