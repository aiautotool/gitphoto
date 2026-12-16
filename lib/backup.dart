import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'github.dart';
import 'kcv.dart';

const cap = 1024 * 1024 * 1024;
const rootId = '00000000000000000000000000000000';
const rootPath = '/contents/.kcv/root.kcv';
Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s));
String fingerprint(String key, String label) {
  final sub = Hmac(sha256, Kcv.decode(key)).convert(bytes('kcv/v1/dedup'));
  return Hmac(
    sha256,
    sub.bytes,
  ).convert(bytes(label)).toString().substring(0, 32);
}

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
    } else {
      await put(rootId, rootPath, marker);
    }
  }

  Future<void> put(String id, String path, Uint8List plain) async {
    await guard();
    await git.check(!readOnly);
    final apiSize = (git.size ?? (cap ~/ 1024)) * 1024;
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
      if (used + plain.length + 44 > cap) {
        throw GitFailure('Tạm dừng ở ngưỡng thử nghiệm 1 GiB.');
      }
      final encoded = await Isolate.run(() => encodeObject(id, secret, plain));
      await git.check(!readOnly);
      await guard();
      await git.request(path, body: encoded);
      used += plain.length + 44;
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

  Future<Map> resource(File file, String name) async {
    final size = await file.length();
    if (size == 0) throw const FileSystemException();
    if (size > cap) throw const FileSystemException('over-limit');
    final reader = await file.open();
    final parts = <String>[];
    try {
      while (await reader.position() < size) {
        await guard();
        final chunk = await reader.read(limit);
        if (chunk.isEmpty) throw const FileSystemException();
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
    for (final Map file in data['files']) {
      await _readResource(file, null);
      total += file['size'] as int;
    }
    return total;
  }

  Future<void> restoreFile(Map resource, File out) =>
      _readResource(resource, out);
  Future<void> _readResource(Map resource, File? out) async {
    final length = resource['size'] as int;
    final parts = resource['parts'] as List;
    if (length <= 0 ||
        length > cap ||
        parts.length != (length + limit - 1) ~/ limit) {
      throw FormatException();
    }
    final writer = await out?.open(mode: FileMode.write);
    try {
      var remaining = length;
      for (final String id in parts) {
        await guard();
        final blob = await git.download(id);
        confirmBlob(git.path(id), blob);
        final secret = key;
        final plain = await Isolate.run(() => decodePart(id, secret, blob));
        if (plain.length != (remaining > limit ? limit : remaining)) {
          throw FormatException();
        }
        await writer?.writeFrom(plain);
        remaining -= plain.length;
      }
    } finally {
      await writer?.close();
    }
  }
}

String chunkId(String key, Uint8List data) =>
    fingerprint(key, 'chunk/${sha256.convert(data)}');
Future<String> encodeObject(String id, String key, Uint8List plain) async =>
    jsonEncode({
      'message': 'Add encrypted KCV object',
      'content': base64Encode(await Kcv(id, key).seal(plain)),
    });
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

List<String> catalogIds(Map<String, String> tree) {
  final pattern = RegExp(r'^\.kcv/catalog/([a-f0-9]{2})/([a-f0-9]{32})\.kcv$');
  return [
    for (final path in tree.keys)
      if (pattern.firstMatch(path) case final RegExpMatch m)
        if (m[2]!.startsWith(m[1]!)) m[2]!,
  ];
}

String previewPath(String id) =>
    '/contents/.kcv/previews/${id.substring(0, 2)}/$id.kcv';

String gitBlobSha(Uint8List blob) {
  final buffer = BytesBuilder(copy: false)
    ..add(utf8.encode('blob ${blob.length}\x00'))
    ..add(blob);
  return sha1.convert(buffer.takeBytes()).toString();
}

String catalogPath(String id) =>
    '/contents/.kcv/catalog/${id.substring(0, 2)}/$id.kcv';

Future<Map> decodeManifest(String key, String id, Uint8List blob) async {
  final data = await Kcv(id, key).open(blob);
  if (fingerprint(key, 'manifest/${sha256.convert(data)}') != id) {
    throw FormatException();
  }
  final m = jsonDecode(utf8.decode(data));
  if (m['v'] != 1 ||
      !['image', 'video', 'live'].contains(m['type']) ||
      m['files'].length != (m['type'] == 'live' ? 2 : 1)) {
    throw FormatException();
  }
  return m;
}
