import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'vault_design.dart';
import 'sync.dart';
import 'preview_cache.dart';
import 'cloud_status.dart';
import 'key_screen.dart';
import 'remote_library.dart';
import 'free_space.dart';

void storagePage(BuildContext context) => Navigator.push(
  context,
  MaterialPageRoute(builder: (_) => const VaultStorage()),
);
String bytesLabel(int bytes) => bytes >= 1048576
    ? '${(bytes / 1048576).toStringAsFixed(1)} MiB'
    : '${(bytes / 1024).toStringAsFixed(1)} KiB';

class VaultStorage extends StatefulWidget {
  const VaultStorage({super.key});
  @override
  State<VaultStorage> createState() => _VaultStorageState();
}

class _VaultStorageState extends State<VaultStorage> {
  int? used;
  int size = 0;
  String? repo;
  String message = '';
  bool busy = true;
  @override
  void initState() {
    super.initState();
    read();
  }

  Future<void> read({bool clean = false}) async {
    setState(() => busy = true);
    try {
      final data = jsonDecode(await selected() ?? '{}');
      repo = data['repo'];
      size = 0;
      used = null;
      message = '';
      if (repo == null) {
        message = 'Chưa chọn kho GitHub.';
        return;
      }
      final int id = data['id'];
      used = await prefs.getInt('used.$id');
      final key = await store.read(key: 'key.$id');
      if (key == null) {
        message = 'Cần nhập khóa để kiểm tra bộ nhớ đệm.';
        return;
      }
      final cache = await PreviewCache.open(id, key);
      await for (final f in cache.dir.list(followLinks: false)) {
        if (f is! File ||
            !RegExp(
              r'^t-[a-f0-9]{32}\.bin$',
            ).hasMatch(f.uri.pathSegments.last)) {
          continue;
        }
        if (clean) {
          await f.delete();
        } else {
          size += await f.length();
        }
      }
      if (clean) message = 'Đã dọn ảnh thu nhỏ trên máy.';
    } catch (_) {
      message = 'Không đọc được toàn bộ dữ liệu. Hãy thử lại.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> clean() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Dọn ảnh thu nhỏ?'),
        content: const Text(
          'Ảnh thu nhỏ cần tải lại khi xem Vault. Ảnh gốc và bản sao trên GitHub vẫn được giữ.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Dọn'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await read(clean: true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Dung lượng'), centerTitle: true),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.storage),
          title: Text(
            'Dung lượng kho',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
          ),
        ),
        Text(repo ?? 'GitHub'),
        const SizedBox(height: 12),
        if (busy)
          const LinearProgressIndicator()
        else if (used != null)
          Text(
            'Đã dùng khoảng ${displaySize(used!)}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          )
        else
          const Text('Chưa có số liệu dung lượng.'),
        const SizedBox(height: 12),
        const Text('Ảnh tối đa 1 GB. Video tự chia khối 8 MiB.'),
        const SizedBox(height: 22),
        GroupBox([
          ListTile(
            leading: const Icon(Icons.cleaning_services_outlined),
            title: const Text('Dọn bộ nhớ đệm'),
            subtitle: Text('Ảnh thu nhỏ trên máy · ${bytesLabel(size)}'),
            onTap: busy || size == 0 ? null : clean,
            trailing: const Icon(Icons.chevron_right),
          ),
        ]),
        if (message.isNotEmpty) Text(message),
        if (Platform.isIOS && repo != null)
          GroupBox([
            entry(
              Icons.phone_iphone,
              'Giải phóng dung lượng iPhone',
              () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const FreeSpace()),
              ),
              detail: 'Kiểm tra bản sao trước khi xóa ảnh gốc',
            ),
          ]),
      ],
    ),
  );
}

class RestoreHub extends StatelessWidget {
  final VoidCallback showBackup;
  const RestoreHub({super.key, required this.showBackup});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Khôi phục Vault'), centerTitle: true),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FutureBuilder(
          future: selected(),
          builder: (_, s) => GroupBox([
            ListTile(
              leading: const Icon(Icons.layers_outlined),
              title: const Text('Kho đã chọn'),
              subtitle: Text(
                s.data == null ? 'Chưa chọn kho' : jsonDecode(s.data!)['repo'],
              ),
              onTap: showBackup,
              trailing: const Icon(Icons.chevron_right),
            ),
          ]),
        ),
        const GroupBox([KeyTile()]),
        primary(
          'Mở thư viện GitHub',
          Icons.photo_library_outlined,
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => Scaffold(
                appBar: AppBar(title: const Text('Thư viện GitHub')),
                body: SafeArea(child: RemoteLibrary(showBackup: showBackup)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const FreeSpace(audit: true)),
          ),
          icon: const Icon(Icons.verified_user_outlined),
          label: const Text('Xác minh bản gốc trong kho'),
        ),
      ],
    ),
  );
}

class StorageSummary extends StatefulWidget {
  final String repo;
  const StorageSummary({super.key, required this.repo});
  @override
  State<StorageSummary> createState() => _StorageSummaryState();
}

class _StorageSummaryState extends State<StorageSummary> {
  late Future<(int?, bool?)> snapshot = read();
  Future<(int?, bool?)> read() async {
    final config = jsonDecode(await selected() ?? '{}');
    final size = await prefs.getInt('used.${config["id"]}');
    bool? wifi;
    if (Platform.isIOS) {
      try {
        wifi = (await backgroundChannel.invokeMapMethod<String, bool>(
          'check',
        ))?['wifi'];
      } catch (_) {
        wifi = null;
      }
    }
    return (size, wifi);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: snapshot,
    builder: (_, s) {
      final used = s.data?.$1;
      final wifi = s.data?.$2;
      return Column(
        children: [
          if (Platform.isIOS) ...[
            ListTile(
              leading: const Icon(Icons.wifi, color: sea),
              title: const Text('Kết nối mạng'),
              subtitle: Text(
                wifi == null
                    ? 'Chưa xác định'
                    : wifi
                    ? 'Wi-Fi'
                    : 'Chưa có Wi-Fi phù hợp',
              ),
              trailing: IconButton(
                tooltip: 'Kiểm tra mạng',
                onPressed: () => setState(() => snapshot = read()),
                icon: const Icon(Icons.refresh),
              ),
            ),
            const Divider(height: 1, indent: 54),
          ],
          ListTile(
            onTap: () => storagePage(context),
            leading: const Icon(Icons.storage_outlined),
            title: const Text('Dung lượng kho'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.repo),
                if (used != null) ...[
                  const SizedBox(height: 6),
                  Text('Đã dùng khoảng ${displaySize(used)}'),
                ],
              ],
            ),
            trailing: const Icon(Icons.chevron_right),
          ),
        ],
      );
    },
  );
}
