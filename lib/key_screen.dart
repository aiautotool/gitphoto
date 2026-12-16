import 'dart:convert';
import 'dart:isolate';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:cryptography/cryptography.dart';
import 'account.dart';
import 'backup.dart';
import 'cloud_status.dart';
import 'github.dart';
import 'key_file.dart';
import 'sync.dart';

Future<Uint8List> _exportFile(int id, String key, String password) =>
    Isolate.run(() => KeyFile.wrap(id, key, password));
Future<String> _openFile(Uint8List file, int id, String password) =>
    Isolate.run(() => KeyFile.unwrap(file, id, password));

enum KeyAction { export, check, restore }

class KeyTile extends StatelessWidget {
  const KeyTile({super.key});
  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.key_rounded, color: Colors.blue),
    title: const Text('Khóa khôi phục'),
    subtitle: const Text('Xuất, kiểm tra hoặc nhập tệp .kcvkey'),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const KeyScreen()),
    ),
  );
}

class KeyScreen extends StatefulWidget {
  final String? repo;
  final int? id;
  const KeyScreen({super.key, this.repo, this.id});
  @override
  State<KeyScreen> createState() => _KeyScreenState();
}

class _KeyScreenState extends State<KeyScreen> {
  static const channel = MethodChannel('kcv/keys');
  String? repo;
  int? id;
  bool hasKey = false, busy = true, imported = false;
  String status = 'Đang đọc cấu hình…';
  @override
  void initState() {
    super.initState();
    init();
  }

  Future<void> init() async {
    try {
      final config = jsonDecode(await selected() ?? '{}');
      repo = widget.repo ?? config['repo'];
      id = widget.id ?? config['id'];
      hasKey = id != null && await store.read(key: 'key.$id') != null;
      status = id == null
          ? 'Đăng nhập GitHub trong tab Sao lưu và chọn kho. Nếu là kho cũ, chọn Nhập tệp khóa.'
          : '';
    } catch (_) {
      status = 'Không đọc được Keychain. Hãy mở khóa máy và thử lại.';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> verify(String key) async {
    final c = http.Client();
    try {
      final git = GitHub(repo!, await tokenFor(AccountApi(c)), c)
        ..identity = id!;
      await Archive(git, key, () async => true, readOnly: true).verifyRoot();
    } finally {
      c.close();
    }
  }

  void update(String value) {
    if (mounted) setState(() => status = value);
  }

  Future<void> handle(KeyAction action) async {
    if (busy || id == null) return;
    final exporting = action == KeyAction.export;
    final identity = id!;
    setState(() {
      busy = true;
      status = 'Đang xác thực…';
    });
    try {
      if (await channel.invokeMethod<bool>('authenticate') != true ||
          !mounted) {
        update('Chưa xác thực trên iPhone.');
        return;
      }
      Uint8List? input;
      if (!exporting) {
        // Face ID may finish before UIKit reactivates the scene.
        for (
          int i = 0;
          i < 30 &&
              WidgetsBinding.instance.lifecycleState !=
                  AppLifecycleState.resumed;
          i++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        if (!mounted) return;
        input = await channel.invokeMethod<Uint8List>('import');
        if (input == null || !mounted) {
          update('Đã hủy chọn tệp.');
          return;
        }
      }
      if (!mounted) return;
      final pass = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _PasswordDialog(exporting),
      );
      if (pass == null || !mounted) {
        update('Đã hủy. Không thay đổi khóa.');
        return;
      }
      final stored = await store.read(key: 'key.$identity');
      if (exporting) {
        if (stored == null) throw GitFailure('Không có khóa trên thiết bị.');
        update('Đang mã hóa bản sao khóa…');
        final data = await _exportFile(identity, stored, pass);
        if (!mounted) return;
        final ok = await channel.invokeMethod<bool>('export', data);
        update(
          ok == true
              ? 'Đã xuất tệp khóa. Hãy kiểm tra lại tệp và cất mật khẩu riêng.'
              : 'Đã hủy lưu tệp.',
        );
        return;
      }
      update('Đang giải mã tệp…');
      final file = input!;
      final candidate = await _openFile(file, identity, pass);
      if (!mounted) return;
      update('Đang đối chiếu khóa với GitHub…');
      await verify(candidate);
      if (!mounted) return;
      if (action == KeyAction.check) {
        update(
          'Tệp và mật khẩu hợp lệ. Khóa mở được kho $repo. Không thay đổi Keychain.',
        );
        return;
      }
      if (stored != candidate) {
        final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Lưu khóa vào Keychain?'),
            content: Text(
              'Đã xác minh với $repo. ${stored == null ? "Khóa này sẽ được lưu trên iPhone." : "Khóa hiện có khác với tệp. Ứng dụng sẽ giữ lại khóa cũ trong Keychain."} Không thay đổi dữ liệu trên GitHub.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Hủy'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Nhập khóa'),
              ),
            ],
          ),
        );
        if (yes != true || !mounted) {
          update('Đã hủy nhập khóa.');
          return;
        }
        if (await store.read(key: 'key.$identity') != stored) {
          throw GitFailure('Khóa trên máy đã thay đổi. Vui lòng thử lại.');
        }
        if (stored != null) {
          await store.write(
            key: 'previous.$identity.${fingerprint(stored, "previous")}',
            value: stored,
          );
        }
        await store.write(key: 'key.$identity', value: candidate);
        if (await store.read(key: 'key.$identity') != candidate) {
          throw GitFailure('Không xác nhận được thao tác lưu vào Keychain.');
        }
      }
      cachedSecret = null;
      progress.value = ('', CloudState.pending);
      hasKey = true;
      imported = true;
      update(
        stored == candidate
            ? 'Khóa trên iPhone đã trùng khớp với tệp và kho GitHub.'
            : 'Đã nhập khóa và xác minh kho GitHub.',
      );
    } on WrongVault {
      update('Tệp thuộc kho khác. Hãy chọn đúng kho GitHub.');
    } on SecretBoxAuthenticationError {
      update(
        'Mật khẩu không đúng hoặc tệp bị sửa. Khóa trên máy vẫn được giữ.',
      );
    } on FormatException {
      update('Tệp khóa không hợp lệ hoặc phiên bản không được hỗ trợ.');
    } on GitFailure catch (e) {
      update(e.message);
    } on PlatformException catch (e) {
      update(
        e.code == 'invalid'
            ? 'Không đọc được tệp .kcvkey. Hãy tải tệp về máy rồi thử lại.'
            : 'Không thể xác thực hoặc truy cập Tệp và Keychain.',
      );
    } catch (_) {
      update('Không thể hoàn tất. Kiểm tra kết nối GitHub và thử lại.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Khóa khôi phục')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Icon(
              Icons.enhanced_encryption_outlined,
              size: 52,
              color: Colors.blue,
            ),
            const SizedBox(height: 12),
            Text(
              repo ?? 'Chưa chọn kho',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 18),
            const Text(
              'Tệp .kcvkey chứa khóa đã mã hóa bằng mật khẩu riêng. Không chứa ảnh, token hay mật khẩu GitHub.',
            ),
            const SizedBox(height: 12),
            const Text(
              'Cất tệp ngoài iPhone, ví dụ trong iCloud Drive hoặc USB. Lưu mật khẩu ở nơi khác. Nếu mất khóa gốc và quên mật khẩu, bạn không thể giải mã bản sao.',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 22),
            if (hasKey)
              FilledButton.icon(
                onPressed: busy ? null : () => handle(KeyAction.export),
                icon: const Icon(Icons.ios_share),
                label: const Text('Xuất tệp khóa'),
              ),
            if (id != null) ...[
              OutlinedButton.icon(
                onPressed: busy ? null : () => handle(KeyAction.check),
                icon: const Icon(Icons.verified_user_outlined),
                label: const Text('Kiểm tra tệp khóa'),
              ),
              OutlinedButton.icon(
                onPressed: busy ? null : () => handle(KeyAction.restore),
                icon: const Icon(Icons.file_open_outlined),
                label: const Text('Nhập tệp khóa'),
              ),
            ],
            if (busy) const LinearProgressIndicator(),
            const SizedBox(height: 12),
            Text(status),
            if (imported && widget.id != null)
              FilledButton(
                onPressed: busy ? null : () => Navigator.pop(context, true),
                child: const Text('Mở kho đã khôi phục'),
              ),
          ],
        ),
      ),
    ),
  );
}

class _PasswordDialog extends StatefulWidget {
  final bool exporting;
  const _PasswordDialog(this.exporting);
  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final pass = TextEditingController(), repeat = TextEditingController();
  String? error;
  @override
  void dispose() {
    pass.dispose();
    repeat.dispose();
    super.dispose();
  }

  Widget field(TextEditingController controller, String label) => TextField(
    controller: controller,
    obscureText: true,
    autocorrect: false,
    enableSuggestions: false,
    decoration: InputDecoration(labelText: label),
  );
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.exporting ? 'Đặt mật khẩu tệp' : 'Mở tệp khóa'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.exporting)
            const Text(
              'Dùng ít nhất 12 ký tự. Nên tạo mật khẩu dài, riêng biệt bằng trình quản lý mật khẩu.',
            ),
          field(pass, 'Mật khẩu tệp'),
          if (widget.exporting) field(repeat, 'Nhập lại mật khẩu'),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          if (pass.text.trim().runes.length < 12) {
            setState(() => error = 'Cần ít nhất 12 ký tự.');
            return;
          }
          if (widget.exporting && repeat.text != pass.text) {
            setState(() => error = 'Hai mật khẩu chưa khớp.');
            return;
          }
          Navigator.pop(context, pass.text);
        },
        child: Text(widget.exporting ? 'Chọn nơi lưu' : 'Giải mã'),
      ),
    ],
  );
}
