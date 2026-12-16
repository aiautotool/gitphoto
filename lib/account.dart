import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'github.dart';

const clientId = 'Ov23liarV3IGzcamS3fx';

class AccountApi {
  final http.Client client;
  AccountApi(this.client);
  Future<dynamic> send(
    Uri uri, {
    String? token,
    Map<String, String>? form,
    Map? json,
  }) async {
    final req = http.Request(form == null && json == null ? 'GET' : 'POST', uri)
      ..followRedirects = false;
    req.headers['Accept'] = uri.host == 'api.github.com'
        ? 'application/vnd.github+json'
        : 'application/json';
    req.headers['User-Agent'] = 'KCT-Vault/0.3.1';
    req.persistentConnection = false;
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    if (form != null) req.bodyFields = form;
    if (json != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(json);
    }
    final response = await http.Response.fromStream(
      await client.send(req).timeout(const Duration(seconds: 30)),
    ).timeout(const Duration(seconds: 30));
    if (![200, 201].contains(response.statusCode)) {
      throw GitFailure(switch (response.statusCode) {
        401 => 'Phiên hết hạn. Hãy đăng nhập lại.',
        422 => 'Tên kho đã tồn tại hoặc không hợp lệ.',
        403 || 429 => 'Kiểm tra quyền hoặc giới hạn GitHub.',
        _ => 'GitHub HTTP ${response.statusCode}',
      }, response.statusCode);
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  Future<Map> start() async => await send(
    Uri.https('github.com', '/login/device/code'),
    form: {'client_id': clientId, 'scope': 'repo'},
  );
  Future<Map> exchange(Map<String, String> fields) async => await send(
    Uri.https('github.com', '/login/oauth/access_token'),
    form: {'client_id': clientId, ...fields},
  );
  Future<Map> poll(
    Map device,
    bool Function() active, {
    bool Function()? foreground,
    void Function()? reconnect,
  }) async {
    var seconds = device['interval'] as int? ?? 5;
    final expires = device['deadline'] == null
        ? DateTime.now().add(Duration(seconds: device['expires_in']))
        : DateTime.fromMillisecondsSinceEpoch(device['deadline']);
    var failures = 0;
    while (active() && DateTime.now().isBefore(expires)) {
      await Future.delayed(Duration(seconds: seconds));
      while (active() &&
          foreground != null &&
          !foreground() &&
          DateTime.now().isBefore(expires)) {
        await Future.delayed(const Duration(milliseconds: 500));
      }
      if (!active() || !DateTime.now().isBefore(expires)) break;
      Map data;
      try {
        data = await exchange({
          'device_code': device['device_code'],
          'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
        });
        failures = 0;
      } catch (e) {
        if (e is! http.ClientException &&
            e is! TimeoutException &&
            !(e is GitFailure && (e.status ?? 0) >= 500)) {
          rethrow;
        }
        if (++failures > 3) rethrow;
        reconnect?.call();
        continue;
      }
      if (data['access_token'] != null) return data;
      if (data['error'] == 'slow_down') {
        seconds += 5;
        continue;
      }
      if (data['error'] != 'authorization_pending') {
        throw GitFailure('Đăng nhập bị từ chối hoặc mã đã hết hạn.');
      }
    }
    throw GitFailure('Đã hủy hoặc hết hạn đăng nhập.');
  }

  Future<List<String>> repos(String token) async {
    final result = <String>[];
    for (int page = 1; ; page++) {
      final List items = await send(
        Uri.https('api.github.com', '/user/repos', {
          'visibility': 'private',
          'per_page': '100',
          'page': '$page',
          'sort': 'updated',
        }),
        token: token,
      );
      for (final item in items) {
        if (item['private'] == true &&
            item['visibility'] == 'private' &&
            item['permissions']?['push'] == true &&
            item['archived'] != true &&
            item['disabled'] != true) {
          result.add(item['full_name']);
        }
      }
      if (items.length < 100) return result;
    }
  }

  Future<String> create(String token, String name) async {
    final item = await send(
      Uri.https('api.github.com', '/user/repos'),
      token: token,
      json: {'name': name, 'private': true, 'auto_init': true},
    );
    if (item['private'] != true || item['visibility'] != 'private') {
      throw GitFailure('Không xác nhận được kho private.');
    }
    return item['full_name'];
  }
}
