import 'portable_search.dart';
import 'dart:typed_data';
import 'gallery_stub.dart' if (dart.library.io) 'gallery.dart';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'github.dart';
import 'kcv.dart';

void main() => runApp(
  MaterialApp(
    builder: protectApp,
    debugShowCheckedModeBanner: false,
    title: 'KCT Vault',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff00878b))
          .copyWith(
            surface: Colors.white,
            onSurface: const Color(0xff091530),
            primary: const Color(0xff008388),
            outlineVariant: const Color(0xffdce3ea),
          ),
      scaffoldBackgroundColor: Colors.white,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
    ),
    darkTheme: ThemeData(
      brightness: Brightness.dark,
      colorSchemeSeed: const Color(0xff00878b),
    ),
    home: gallery((file) => Vault(initial: file)),
  ),
);

class Vault extends StatefulWidget {
  final XFile? initial;
  const Vault({super.key, this.initial});
  @override
  State<Vault> createState() => _VaultState();
}

class _VaultState extends State<Vault> {
  final repo = TextEditingController(),
      token = TextEditingController(),
      secret = TextEditingController(),
      id = TextEditingController();
  bool busy = false, show = false, saved = false;
  String status = 'Chọn ảnh để thử mã hóa ngay trên thiết bị.';
  late XFile? file = widget.initial;
  @override
  void dispose() {
    for (final c in [repo, token, secret, id]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> run(String action) async {
    setState(() {
      busy = true;
      status = 'Đang xử lý…';
    });
    final client = http.Client();
    try {
      if (action == 'pick') {
        final selected = await openFile(
          acceptedTypeGroups: [
            const XTypeGroup(
              label: 'Ảnh',
              extensions: ['jpg', 'jpeg', 'png', 'heic', 'heif'],
              uniformTypeIdentifiers: [
                'public.jpeg',
                'public.png',
                'public.heic',
                'public.heif',
              ],
              mimeTypes: [
                'image/jpeg',
                'image/png',
                'image/heic',
                'image/heif',
              ],
            ),
          ],
        );
        if (selected != null) {
          file = selected;
        }
        status = file == null
            ? 'Chưa chọn ảnh.'
            : 'Đã chọn ${await file!.length()} byte.';
        return;
      }
      final remote = action != 'local';
      final upload = action == 'put';
      final api = remote
          ? GitHub(repo.text.trim(), token.text.trim(), client)
          : null;
      if (action == 'check') {
        await api!.check(true);
        status =
            'Kho private có quyền push theo GitHub. Dung lượng báo cáo ${api.size ?? "—"} KiB. Quyền ghi token được kiểm chứng khi tải lên.';
        return;
      }
      final source = file;
      if (action != 'get' && source == null) {
        status = 'Hãy chọn ảnh.';
        return;
      }
      if (source != null && await source.length() > limit) {
        status = 'Ảnh vượt 8 MiB.';
        return;
      }
      final data = await source?.readAsBytes();
      if (!mounted) return;
      final object = action == 'get' ? id.text.trim() : newId();
      final codec = Kcv(object, secret.text.trim());
      var timing = '';
      if (action != 'get') {
        final timer = Stopwatch()..start();
        final encoded = upload ? await SealedUpload.create(codec, data!) : null;
        final blob = upload ? Uint8List(0) : await codec.seal(data!);
        timer.stop();
        timing = 'Mã hóa ${timer.elapsedMilliseconds} ms · ';
        if (upload) {
          if (!mounted) return;
          setState(() {
            id.text = object;
            status = 'Đang ghi và đọc lại từ GitHub…';
          });
          await api!.upload(object, encoded!);
        } else {
          final plain = await codec.open(blob);
          if (sha256.convert(plain) != sha256.convert(data!)) {
            throw FormatException();
          }
          status =
              '${timing}SHA-256 khớp tại máy\n${data.length} → ${blob.length} byte (+44)';
          return;
        }
      }
      final blob = await api!.download(object);
      final restored = await codec.open(blob);
      final digest = sha256.convert(restored);
      status = data == null
          ? 'GCM hợp lệ. Chưa đối chiếu nguồn.'
          : digest == sha256.convert(data)
          ? 'SHA-256 khớp ảnh đã chọn.'
          : 'SHA-256 KHÔNG KHỚP ảnh đã chọn.';
      status +=
          '\n$timing${restored.length} → ${blob.length} byte (+44)\nSHA-256  $digest\nKho GitHub báo cáo ${api.size ?? "—"} KiB.';
    } on GitFailure catch (e) {
      status = e.message;
    } on FormatException {
      status =
          'Kiểm tra định dạng kho, token, khóa, mã đối tượng hoặc tệp KCV.';
    } catch (_) {
      status =
          'Chưa xác minh được. Kiểm tra mạng, quyền, khóa và tính toàn vẹn. Nếu đã gửi, thử đọc lại theo mã.';
    } finally {
      client.close();
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  Widget field(
    TextEditingController c,
    String label, {
    bool hide = false,
    Widget? suffix,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextField(
      controller: c,
      enabled: !busy,
      obscureText: hide,
      enableSuggestions: false,
      autocorrect: false,
      decoration: InputDecoration(labelText: label, suffixIcon: suffix),
      onChanged: (_) => setState(() {
        status = 'Thông tin đã thay đổi.';
        if (c == secret) saved = false;
      }),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sao lưu GitHub'),
        actions: [
          TextButton(
            onPressed: busy
                ? null
                : () => setState(() {
                    for (final c in [repo, token, secret, id]) {
                      c.clear();
                    }
                    file = null;
                    saved = show = false;
                    status = 'Đã đóng phiên.';
                  }),
            child: const Text('Đóng phiên'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text('Kiểm chứng bản sao', style: theme.textTheme.headlineMedium),
              const Text('KCV Binary V1   /   AES-256-GCM   /   Tối đa 8 MiB'),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: busy ? null : () => run('pick'),
                icon: const Icon(Icons.image_outlined),
                label: Text(file?.name ?? 'Chọn JPEG, PNG hoặc HEIC'),
              ),
              if (file != null)
                TextButton(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          file = null;
                          status = 'Đã bỏ chọn.';
                        }),
                  child: const Text('Bỏ chọn ảnh'),
                ),
              field(
                secret,
                'Recovery Key',
                hide: !show,
                suffix: IconButton(
                  onPressed: busy ? null : () => setState(() => show = !show),
                  icon: Icon(show ? Icons.visibility_off : Icons.visibility),
                ),
              ),
              Wrap(
                spacing: 12,
                children: [
                  TextButton(
                    onPressed: busy || secret.text.isNotEmpty
                        ? null
                        : () => setState(() {
                            secret.text = base64Url.encode(randomBytes(32));
                            show = true;
                            saved = false;
                          }),
                    child: const Text('Tạo khóa'),
                  ),
                  OutlinedButton(
                    onPressed: busy ? null : () => run('local'),
                    child: const Text('Thử tại máy'),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (busy) const LinearProgressIndicator(),
                    SelectableText(status),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'GitHub Private Repository',
                style: theme.textTheme.titleLarge,
              ),
              field(repo, 'owner/repo'),
              field(token, 'Token · chỉ giữ trong phiên', hide: true),
              OutlinedButton.icon(
                icon: const Icon(Icons.search),
                label: const Text('Tìm trong Vault và quản lý nhãn'),
                onPressed:
                    busy ||
                        repo.text.isEmpty ||
                        token.text.isEmpty ||
                        secret.text.isEmpty
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PortableSearch(
                            repo: repo.text.trim(),
                            token: token.text.trim(),
                            secret: secret.text.trim(),
                          ),
                        ),
                      ),
              ),
              field(id, 'Mã đối tượng để đọc lại'),
              const Text(
                'Mỗi lần tải lên tạo một commit và mã mới. Lưu mã cùng khóa ở nơi an toàn. Mất khóa sẽ mất khả năng giải mã.',
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: saved,
                onChanged: busy ? null : (v) => setState(() => saved = v!),
                title: const Text('Tôi đã lưu khóa và đồng ý ghi vào kho này'),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: busy ? null : () => run('check'),
                    child: const Text('Kết nối'),
                  ),
                  OutlinedButton(
                    onPressed: busy ? null : () => run('get'),
                    child: const Text('Đọc và giải mã'),
                  ),
                  FilledButton(
                    onPressed: busy || !saved || file == null
                        ? null
                        : () => run('put'),
                    child: const Text('Tải lên và xác minh'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
