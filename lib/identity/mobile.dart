import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../sync.dart';
import '../cloud_status.dart';
import '../vault_lock.dart';
import 'mapping.dart';

Future<String?> currentSlot() async {
  final raw = await selected();
  if (raw == null) return null;
  final id = jsonDecode(raw)['id'] as int;
  final key = await journal.load(id);
  return key == null ? null : mappingSlot(id, key);
}

final mapping = IdentityMapping(
  currentSlot,
  (k) => store.read(key: k),
  (k, v) => v == null ? store.delete(key: k) : store.write(key: k, value: v),
);
Future<void>? _initialization;
Future<void> _init() async {
  final ios = Platform.isIOS
      ? await auth.invokeMethod<String>('googleClient')
      : null;
  if (Platform.isIOS && (ios == null || !ios.startsWith('435063156240-'))) {
    throw const FormatException();
  }
  await GoogleSignIn.instance.initialize(
    clientId: ios,
    serverClientId: webClient,
  );
}

class GoogleTile extends StatefulWidget {
  const GoogleTile({super.key});
  @override
  State<GoogleTile> createState() => _GoogleTileState();
}

class _GoogleTileState extends State<GoogleTile> {
  String? slot, raw, error;
  LinkedGoogleAccount? account;
  bool busy = true;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      slot = await currentSlot();
      raw = slot == null ? null : await mapping.read(slot!);
      account = raw == null ? null : LinkedGoogleAccount.decode(raw!);
    } catch (_) {
      slot = null;
      error = 'Không đọc được liên kết';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> change(bool unlink) async {
    final target = slot, previous = raw;
    if (target == null || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    LinkedGoogleAccount? next;
    try {
      if (!unlink) {
        try {
          await (_initialization ??= _init());
        } catch (_) {
          _initialization = null;
          rethrow;
        }
        final user = await GoogleSignIn.instance.authenticate();
        const scopes = ['openid', 'email'];
        final client = user.authorizationClient;
        final grant =
            await client.authorizationForScopes(scopes) ??
            await client.authorizeScopes(scopes);
        final req = http.Request(
          'GET',
          Uri.https('openidconnect.googleapis.com', '/v1/userinfo'),
        )..followRedirects = false;
        req.headers['Authorization'] = 'Bearer ${grant.accessToken}';
        final response = await req
            .send()
            .then(http.Response.fromStream)
            .timeout(const Duration(seconds: 20));
        if (response.statusCode != 200) {
          throw StateError('Google verification failed');
        }
        next = LinkedGoogleAccount.verified(
          user.id,
          jsonDecode(utf8.decode(response.bodyBytes)),
        );
      }
      if (!mounted || locked.value) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            unlink
                ? 'Gỡ liên kết Google?'
                : account == null
                ? 'Liên kết Google?'
                : 'Đổi tài khoản Google?',
          ),
          content: Text(
            [
              if (account != null) account!.email,
              if (next != null) next.email,
              'Chỉ áp dụng cho kho này trên thiết bị. Khóa khôi phục giữ nguyên.',
            ].join('\n'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Xác nhận'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted || locked.value) return;
      if (!await authenticate()) {
        error = 'Cần xác thực bằng khóa màn hình';
        return;
      }
      if (!mounted || locked.value) return;
      await mapping.replace(target, previous, next);
    } on FormatException {
      error = 'Bản iOS này chưa có cấu hình Google cho KCT Vault';
    } on GoogleSignInException catch (e) {
      if (e.code != GoogleSignInExceptionCode.canceled) {
        error =
            'Google chưa xác nhận đăng nhập. Kiểm tra kết nối và cấu hình ứng dụng.';
      }
    } catch (_) {
      error = 'Không thể thay đổi liên kết Google';
    } finally {
      if (_initialization != null) {
        try {
          await GoogleSignIn.instance.signOut().timeout(
            const Duration(seconds: 5),
          );
        } catch (_) {
          /* Local mapping never depends on a provider session. */
        }
      }
      if (mounted) await load();
    }
  }

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.account_circle_outlined),
    title: Text(account == null ? 'Liên kết Google' : 'Tài khoản Google'),
    subtitle: Text(
      error ??
          (busy
              ? 'Đang kiểm tra…'
              : slot == null
              ? 'Chọn kho và thiết lập khóa trước'
              : account?.email ?? 'Chưa liên kết'),
    ),
    onTap: busy || slot == null ? null : () => change(false),
    trailing: account == null
        ? null
        : IconButton(
            tooltip: 'Gỡ liên kết Google',
            onPressed: busy ? null : () => change(true),
            icon: const Icon(Icons.link_off),
          ),
  );
}
