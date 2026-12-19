import 'native_upload_stub.dart' if (dart.library.io) 'native_upload.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'kcv.dart';

class GitFailure implements Exception {
  final String message;
  final int? status;
  GitFailure(this.message, [this.status]);
}

class GitHub {
  final String repo, token;
  final http.Client client;
  int? size;
  int? identity;
  GitHub(this.repo, this.token, this.client) {
    if (!RegExp(r'^[a-zA-Z0-9-]+/[a-zA-Z0-9_.-]+$').hasMatch(repo) ||
        ['.', '..'].contains(repo.split('/').last) ||
        token.isEmpty) {
      throw FormatException();
    }
  }
  Future<Uint8List> request(
    String path, {
    SealedUpload? sealed,
    Map<String, String>? query,
  }) async {
    final body = sealed?.body;
    if (body != null) {
      if (query != null ||
          !RegExp(
            r'^/contents/(?:\.kcv/root|(?:objects|\.kcv/(?:catalog|previews|records|memories))/[a-f0-9]{2}/[a-f0-9]{32})\.kcv$',
          ).hasMatch(path)) {
        throw const FormatException();
      }
      await check(true);
    }
    final r = http.Request(
      body == null ? 'GET' : 'PUT',
      Uri.https('api.github.com', '/repos/$repo$path', query),
    )..followRedirects = false;
    r.headers.addAll({
      'Authorization': 'Bearer $token',
      'Accept': path.startsWith('/contents/') && body == null
          ? 'application/vnd.github.raw+json'
          : 'application/vnd.github+json',
    });
    if (body != null) {
      r.headers['Content-Type'] = 'application/json';
      r.body = body;
      if (path.startsWith('/contents/objects/')) {
        final code = await sendEncrypted(r.url, token, r.bodyBytes);
        if (code == 201) return Uint8List(0);
        if (code != null) {
          throw GitFailure(
            code <= 0
                ? 'Lượt gửi nền bị gián đoạn. Sẽ kiểm tra lại khi đồng bộ.'
                : 'GitHub HTTP $code',
            code,
          );
        }
      }
    }
    final res = await client.send(r).timeout(const Duration(seconds: 60));
    if (res.statusCode != (body == null ? 200 : 201)) {
      await res.stream.listen(null).cancel();
      throw GitFailure(switch (res.statusCode) {
        401 => 'Token không hợp lệ hoặc hết hạn.',
        403 || 429 => 'Kiểm tra quyền và giới hạn API.',
        404 => 'Không tìm thấy kho hoặc đối tượng, hoặc thiếu quyền.',
        409 || 422 => 'Xung đột hoặc yêu cầu bị từ chối. Kiểm tra lại mã.',
        _ => 'GitHub HTTP ${res.statusCode}',
      }, res.statusCode);
    }
    final data = BytesBuilder(copy: false);
    await for (final part in res.stream.timeout(const Duration(seconds: 60))) {
      if (data.length + part.length > limit + envelopeOverhead) throw FormatException();
      data.add(part);
    }
    return data.takeBytes();
  }

  Future<void> check(bool write) async {
    final info = jsonDecode(utf8.decode(await request('')));
    if (info['private'] != true ||
        info['visibility'] != 'private' ||
        info['full_name'].toString().toLowerCase() != repo.toLowerCase()) {
      throw GitFailure('Chỉ dùng kho private đúng tên.');
    }
    if (info['permissions']?[write ? 'push' : 'pull'] != true) {
      throw GitFailure('Không xác minh được quyền truy cập.');
    }
    if (identity != null && identity != info['id']) {
      throw GitFailure('Định danh kho đã thay đổi.');
    }
    identity = info['id'] as int?;
    size = info['size'] as int?;
  }

  Future<Map<String, String>> tree() async {
    await check(false);
    final result = jsonDecode(
      utf8.decode(await request('/git/trees/HEAD', query: {'recursive': '1'})),
    );
    if (result['truncated'] != false) {
      throw GitFailure(
        'Danh sách GitHub không đầy đủ. Không thể xác minh kho.',
      );
    }
    return {
      for (final entry in result['tree'])
        if (entry['type'] == 'blob' && entry['mode'] == '100644')
          entry['path'] as String: entry['sha'] as String,
    };
  }

  String path(String id) {
    parseId(id);
    return '/contents/objects/${id.substring(0, 2)}/$id.kcv';
  }

  Future<void> upload(String id, SealedUpload sealed) async {
    await request(path(id), sealed: sealed);
  }

  Future<Uint8List> download(String id) async {
    await check(false);
    return request(path(id));
  }
}
