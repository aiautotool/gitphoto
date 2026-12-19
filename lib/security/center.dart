import 'dart:io';
import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';
import 'dart:convert';
import 'dart:isolate';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import '../account.dart';
import '../backup.dart';
import '../cloud_status.dart';
import '../github.dart';
import '../identity/mobile.dart';
import '../identity/mapping.dart';
import '../migration/repository.dart';
import '../sync.dart';
import '../vault_lock.dart';
import 'key_ring.dart';

Future<KeyRing> _create(
  String key,
  String pass,
  String recovery,
  KeyRing? old,
) => Isolate.run(() => KeyRing.create(key, pass, recovery, previous: old));
Future<String> _password(KeyRing ring, String pass) =>
    Isolate.run(() => ring.withPassword(pass));
Future<KeyRing> _change(KeyRing ring, String master, String pass) =>
    Isolate.run(() => ring.changePassword(master, pass));
Future<(KeyRing, String)> _restore(String file, String pass, bool recovery) =>
    Isolate.run(() => KeyRing.restore(file, pass, recovery: recovery));

class SecurityCenter extends StatefulWidget {
  final int? id;
  final String? repo;
  final VoidCallback? reconnect;
  const SecurityCenter({super.key, this.id, this.repo, this.reconnect});
  @override
  State<SecurityCenter> createState() => _SecurityCenterState();
}

class _SecurityCenterState extends State<SecurityCenter> {
  int? id;
  String? repo;
  String note = '';
  bool busy = true, stop = false;
  int? version;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final c = jsonDecode(await selected() ?? '{}');
      id = widget.id ?? c['id'];
      repo = widget.repo ?? c['repo'];
      version = null;
      if (id != null) {
        final raw = await journal.read('key.$id');
        if (raw != null) {
          await journal.load(id!);
          version = raw.startsWith('[')
              ? KeyRing.parse(jsonDecode(raw)[0]).version
              : 0;
        }
      }
    } catch (_) {
      note = 'Không đọc được cấu hình bảo mật.';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<String?> ask(
    String title, {
    bool secret = true,
    bool confirm = false,
  }) async {
    if (!mounted || locked.value) return null;
    return showDialog<String>(
      context: context,
      builder: (_) => _Input(title, secret, confirm),
    );
  }

  Future<bool> agree(String title, String message, {String? code}) async {
    if (!mounted || locked.value) return false;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(title),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message),
                  if (code != null) SelectableText(code),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Hủy'),
              ),
              if (Platform.isIOS && code != null && code.length > 100)
                TextButton(
                  onPressed: () async {
                    try {
                      final saved = await auth.invokeMethod<bool>(
                        'exportV2',
                        Uint8List.fromList(utf8.encode(code)),
                      );
                      if (saved == true && ctx.mounted) {
                        Navigator.pop(ctx, true);
                      }
                    } catch (_) {
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text('Không lưu được gói khóa'),
                          ),
                        );
                      }
                    }
                  },
                  child: const Text('Lưu vào Tệp'),
                ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(code == null ? 'Xác nhận' : 'Đã lưu'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<String?> readPackage() async {
    final file = await openFile();
    if (file == null) return null;
    if (await file.length() > 8192) throw const FormatException();
    return file.readAsString();
  }

  Future<void> run(String op) async {
    if (busy || id == null) return;
    setState(() {
      busy = true;
      stop = false;
      note = 'Đang xác thực…';
    });
    final n = id!, client = http.Client();
    try {
      if (!await authenticate() || !mounted || locked.value) {
        note = 'Chưa xác thực thiết bị';
        return;
      }
      final raw = await journal.read('key.$n');
      final key = await journal.load(n);
      bool active() => mounted && !locked.value && !stop;
      Future<bool> valid() async =>
          active() && await journal.read('key.$n') == raw;
      if (!active()) return;
      setState(() => note = 'Đang xử lý…');
      if (op == 'restore' || op == 'restoreFile') {
        if (raw?.startsWith('[') == true) throw StateError('Existing key');
        final file = op == 'restoreFile'
            ? await readPackage()
            : await ask('Gói khóa V2', secret: false);
        if (file == null) return;
        final recovery = await chooseRecovery();
        if (recovery == null) return;
        final pass = await ask(recovery ? 'Mã khôi phục' : 'Mật khẩu Vault');
        if (pass == null) return;
        final (ring, master) = await _restore(file.trim(), pass, recovery);
        final restored = await ring.runtimeKey(master);
        if (raw != null && bare(restored) != raw) {
          throw StateError('Different legacy key');
        }
        final git = GitHub(repo!, await tokenFor(AccountApi(client)), client)
          ..identity = n;
        await Archive(git, restored, valid, readOnly: true).verifyRoot();
        if (!await agree('Khôi phục Vault?', repo!) || !await valid()) return;
        await journal.activate(n, raw, ring, master, restored);
        cachedSecret = null;
        libraryChanged.value++;
        note = 'Đã khôi phục trên thiết bị.';
        if (mounted && widget.id != null) Navigator.pop(context, true);
        return;
      }
      if (key == null || raw == null) return;
      final ring = raw.startsWith('[')
          ? KeyRing.parse(jsonDecode(raw)[0])
          : null;
      if (op == 'copy' || op == 'renew') {
        final name = await ask('Kho private đích · chủ/kho', secret: false);
        if (name == null ||
            !await agree(
              'Sao chép đến $name?',
              op == 'renew'
                  ? 'Mã hóa lại từng đối tượng bằng khóa dữ liệu mới. Khóa gốc vẫn giữ nguyên.'
                  : 'Giữ nguyên kho nguồn. Chỉ chuyển sang kho đích sau khi xác minh.',
            )) {
          return;
        }
        final token = await tokenFor(AccountApi(client));
        final from = GitHub(repo!, token, client)..identity = n;
        final to = GitHub(name.trim(), token, client);
        await to.check(true);
        final dest = to.identity!;
        if (await journal.read('key.$dest') != null) {
          throw StateError('Already configured');
        }
        final checkpoint = 'copy.v2.$n.$dest';
        await RepositoryMigration(
          Archive(from, key, valid, readOnly: true),
          to,
          () => journal.read(checkpoint),
          (v) => journal.write(checkpoint, v),
          renew: op == 'renew',
        ).run((i, total) {
          if (mounted) setState(() => note = 'Đã kiểm tra $i / $total');
        });
        if (!await valid()) return;
        final (_, master) = await KeyRing.unlock(
          raw,
          n,
          (await journal.read('device.v2.$n'))!,
        );
        await journal.activate(dest, null, ring!, master, key);
        final identity = await journal.read(mappingSlot(n, key));
        if (identity != null) {
          await journal.write(mappingSlot(dest, key), identity);
        }
        note =
            'Đã xác minh $name. Chọn kho này trong Vault để chuyển. Chọn lại kho nguồn để quay về.';
        return;
      }
      String? master;
      if (ring != null) {
        if (op == 'export') {
          final (_, m) = await KeyRing.unlock(
            raw,
            n,
            (await journal.read('device.v2.$n'))!,
          );
          await agree(
            'Gói khóa V2',
            'Lưu toàn bộ chuỗi này ngoài thiết bị, tách riêng mật khẩu và mã khôi phục.',
            code: await ring.backup(m),
          );
          note = 'Gói khóa đã được mã hóa.';
          return;
        }
        final recovery = await chooseRecovery();
        if (recovery == null) return;
        final old = await ask(recovery ? 'Mã khôi phục' : 'Mật khẩu hiện tại');
        if (old == null) return;
        master = recovery
            ? await ring.withRecovery(old)
            : await _password(ring, old);
        if (await ring.runtimeKey(master) != key) {
          throw StateError('Wrong key');
        }
      }
      final renew = op != 'password';
      final code = renew ? freshKey() : null;
      final pass = op == 'recovery'
          ? null
          : await ask('Mật khẩu mới · từ 12 ký tự', confirm: true);
      if (op != 'recovery' && pass == null) return;
      if (!await valid()) return;
      if (code != null &&
          !await agree(
            'Lưu mã khôi phục mới',
            'Cất mã này riêng với gói khóa V2. Các bản sao cũ vẫn có thể mở bằng thông tin cũ.',
            code: code,
          )) {
        return;
      }
      KeyRing next;
      if (op == 'password') {
        next = await _change(ring!, master!, pass!);
      } else if (op == 'recovery') {
        next = await ring!.changeRecovery(master!, code!);
      } else {
        next = await _create(key, pass!, code!, ring);
        master = await next.withRecovery(code);
      }
      if (pass != null && await _password(next, pass) != master) {
        throw StateError('Password verification');
      }
      if (code != null && await next.withRecovery(code) != master) {
        throw StateError('Recovery verification');
      }
      if (!await valid()) return;
      if (!await agree(
        'Lưu gói khóa V2 trước khi áp dụng',
        ring == null
            ? 'Lưu gói này trước khi nâng cấp. Ứng dụng sẽ ghi dấu xác minh đã mã hóa vào kho GitHub private. Thiết bị khác phải nhập cùng gói. Bản app cũ không đọc được dữ liệu mới.'
            : 'Lưu gói mới ngoài thiết bị. Mật khẩu và mã khôi phục cần đi cùng gói tương ứng.',
        code: await next.backup(master),
      )) {
        return;
      }
      if (!await valid()) return;
      if (ring == null) {
        // Publish only a key confirmation object, after the portable backup.
        // A second phone must import that package, never fork the content key.
        final token = await tokenFor(AccountApi(client));
        final git = GitHub(repo!, token, client)..identity = n;
        final runtime = await next.runtimeKey(master);
        await Archive(git, runtime, valid).verifyRoot();
        if (!await valid()) return;
      }
      await journal.activate(n, raw, next, master, key);
      cachedSecret = null;
      libraryChanged.value++;
      note = 'Đã xác minh khóa mới. Ảnh và video được giữ nguyên.';
    } on GitFailure catch (e) {
      note = e.message;
    } catch (_) {
      note = stop
          ? 'Đã dừng. Kho nguồn vẫn được giữ.'
          : 'Không hoàn tất. Kiểm tra thông tin và trạng thái kho trước khi thử lại.';
    } finally {
      client.close();
      if (mounted) {
        if (note == 'Đang xử lý…') note = 'Đã hủy';
        await load();
      }
    }
  }

  Future<bool?> chooseRecovery() async {
    if (!mounted || locked.value) return null;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Xác minh quyền sở hữu'),
        children: [
          for (final r in [false, true])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, r),
              child: Text(r ? 'Mã khôi phục' : 'Mật khẩu Vault'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget row(String title, String op, IconData icon) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      onTap: busy ? null : () => run(op),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Trung tâm bảo mật')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            repo ?? 'Chưa chọn kho',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(
            version == null
                ? 'Chưa có khóa trên máy'
                : version == 0
                ? 'KCV cũ'
                : 'Vault V2 · Khóa chính đời $version',
          ),
          if (note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(note),
            ),
          if (busy) ...[
            const LinearProgressIndicator(),
            TextButton(
              onPressed: () => setState(() => stop = true),
              child: const Text('Dừng'),
            ),
          ],
          if (widget.id == null) const GoogleTile(),
          if (id != null && (version == 0 || version == null)) ...[
            row('Mở tệp khóa V2', 'restoreFile', Icons.file_open),
            row('Dán gói khóa V2', 'restore', Icons.lock_open),
          ],
          if (version == 0)
            row('Nâng cấp bảo vệ V2', 'upgrade', Icons.shield_outlined),
          if ((version ?? 0) > 0) ...[
            row('Đổi mật khẩu Vault', 'password', Icons.password),
            row('Thay mã khôi phục', 'recovery', Icons.key),
            row('Xuất gói khóa V2', 'export', Icons.ios_share),
            row('Thay khóa chính', 'rotate', Icons.autorenew),
            row('Sao chép sang kho private', 'copy', Icons.copy),
            row(
              'Chuyển kho và thay khóa từng tệp',
              'renew',
              Icons.enhanced_encryption,
            ),
          ],
          if (widget.reconnect != null)
            ListTile(
              leading: const Icon(Icons.sync),
              title: const Text('Xác thực lại GitHub'),
              onTap: busy
                  ? null
                  : () {
                      Navigator.pop(context);
                      widget.reconnect!();
                    },
            ),
          const Divider(),
          ExpansionTile(
            title: const Text('Nghi ngờ lộ thông tin?'),
            children: [
              for (final e in {
                'Kiểm tra quyền Google':
                    'https://myaccount.google.com/connections',
                'Thu hồi quyền GitHub':
                    'https://github.com/settings/applications',
                'Kiểm tra thiết bị Google':
                    'https://myaccount.google.com/device-activity',
              }.entries)
                ListTile(
                  title: Text(e.key),
                  onTap: () => launchUrl(
                    Uri.parse(e.value),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
              const Text(
                'Lộ mật khẩu hoặc mã khôi phục? Hãy thay và xuất gói mới. Nếu lộ khóa gốc, dừng sao lưu và chuyển dữ liệu sang kho có khóa gốc độc lập. Thay khóa từng tệp trong cùng hệ khóa chưa đủ. Lịch sử Git và bản sao đã tải về vẫn tồn tại.',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Input extends StatefulWidget {
  final String title;
  final bool secret, confirm;
  const _Input(this.title, this.secret, this.confirm);
  @override
  State<_Input> createState() => _InputState();
}

class _InputState extends State<_Input> {
  String value = '', again = '';
  @override
  Widget build(BuildContext context) {
    Widget field(String label, ValueChanged<String> change) => TextField(
      obscureText: widget.secret,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(labelText: label),
      onChanged: (v) => setState(() => change(v)),
    );
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            field('Nhập thông tin', (v) => value = v),
            if (widget.confirm) field('Nhập lại mật khẩu', (v) => again = v),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed:
              value.isEmpty ||
                  widget.confirm &&
                      (value != again || value.trim().runes.length < 12)
              ? null
              : () => Navigator.pop(context, value),
          child: const Text('Tiếp tục'),
        ),
      ],
    );
  }
}
