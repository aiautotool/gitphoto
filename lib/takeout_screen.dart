import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'takeout.dart';
import 'sync.dart';

class TakeoutScreen extends StatefulWidget {
  const TakeoutScreen({super.key});
  @override
  State<TakeoutScreen> createState() => _TakeoutScreenState();
}

class _TakeoutScreenState extends State<TakeoutScreen> {
  int? repo;
  String destination = '';
  bool linked = false, busy = false, stop = false;
  int steps = 0;
  @override
  void initState() {
    super.initState();
    googleOpen = true;
    googleRunning.addListener(redraw);
    load();
  }

  void redraw() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    googleRunning.removeListener(redraw);
    googleOpen = false;
    stop = true;
    super.dispose();
  }

  Future<void> load() async {
    final config = await store.read(key: 'auto');
    if (config == null) return;
    final data = jsonDecode(config);
    final id = data['id'] as int;
    final source = await store.read(key: 'takeout.$id');
    final flags = await prefs.getInt('guide.$id') ?? 0;
    if (!mounted) return;
    setState(() {
      repo = id;
      destination = data['repo'];
      linked = source != null;
      steps = flags;
    });
  }

  Future<void> run(String mode) async {
    final id = repo;
    if (id == null || busy || googleBusy) return;
    setState(() {
      busy = true;
      stop = false;
    });
    try {
      if (mode == 'unlink') {
        await store.delete(key: 'takeout.$id');
        googleStatus.value = 'Đã ngắt thư mục. Các bản sao vẫn còn trong kho.';
        await load();
        return;
      }
      String? token;
      if (mode != 'scan') {
        final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(
              mode == 'folder'
                  ? 'Tự nhập từ thư mục này?'
                  : 'Nhập ZIP một lần?',
            ),
            content: Text(
              mode == 'folder'
                  ? 'Chỉ chọn thư mục Takeout riêng. Khi mở app và khi iOS cấp lịch nền, KCT Vault sẽ tự đọc ảnh và video Google Photos trong các tệp takeout-*.zip ở cấp đầu tiên, mã hóa và gửi lên $destination. Có thể dùng dữ liệu di động.'
                  : 'Ảnh và video Google Photos trong ZIP sẽ được mã hóa và gửi lên $destination. Có thể dùng dữ liệu di động.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Hủy'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Chọn trong Tệp'),
              ),
            ],
          ),
        );
        if (yes != true || !mounted) return;
        token = await documents.invokeMethod<String>(mode);
        if (token == null || !mounted) return;
        for (
          int n = 0;
          n < 40 &&
              WidgetsBinding.instance.lifecycleState !=
                  AppLifecycleState.resumed;
          n++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        if (!mounted) return;
        if (mode == 'folder') {
          await documents.invokeListMethod<dynamic>('list', {
            'bookmark': token,
          });
          await store.write(key: 'takeout.$id', value: token);
          await load();
        }
      }
      if (!mounted) return;
      await importGoogle(
        repo: id,
        once: mode == 'zip' ? token : null,
        cancelled: () => stop,
      );
    } catch (_) {
      googleStatus.value =
          'Không mở được nguồn. Hãy tải ZIP về Tệp rồi chọn Nhập ZIP.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget step(int n, String label) => CheckboxListTile(
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    value: (steps & (1 << n)) != 0,
    title: Text('${n + 1}. $label'),
    onChanged: repo == null
        ? null
        : (_) {
            setState(() => steps ^= 1 << n);
            prefs.setInt('guide.$repo', steps);
          },
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Google Photos')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Text(
            linked ? 'Đã liên kết thư mục Takeout' : 'Nhập qua Google Takeout',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            repo == null
                ? 'Bật sao lưu GitHub trước khi nhập.'
                : 'Kho nhận · $destination',
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<String>(
            valueListenable: googleStatus,
            builder: (_, status, child) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (busy || googleBusy) const LinearProgressIndicator(),
                if (status.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(status),
                  ),
                if (googleBusy)
                  TextButton(
                    onPressed: stop
                        ? null
                        : () => setState(() {
                            stopGoogle = true;
                            stop = true;
                          }),
                    child: Text(stop ? 'Đang dừng…' : 'Dừng nhập'),
                  ),
                if (linked)
                  FilledButton(
                    onPressed: busy || googleBusy ? null : () => run('scan'),
                    child: const Text('Kiểm tra ZIP mới'),
                  ),
              ],
            ),
          ),
          ExpansionTile(
            initiallyExpanded: !linked,
            tilePadding: EdgeInsets.zero,
            title: const Text('Hướng dẫn thiết lập'),
            subtitle: const Text('Đánh dấu từng bước sau khi hoàn thành'),
            children: [
              step(0, 'Mở Takeout, đăng nhập đúng tài khoản Google.'),
              OutlinedButton.icon(
                icon: const Icon(Icons.open_in_new),
                label: const Text('Mở Google Takeout'),
                onPressed: () async {
                  if (!await launchUrl(
                    Uri.https('takeout.google.com', '/'),
                    mode: LaunchMode.externalApplication,
                  )) {
                    googleStatus.value = 'Mở takeout.google.com trong Safari.';
                  }
                },
              ),
              step(
                1,
                'Bỏ chọn tất cả, chỉ chọn Google Photos rồi bấm Bước tiếp theo.',
              ),
              step(
                2,
                'Chọn Thêm vào Drive, xuất mỗi 2 tháng trong 1 năm, ZIP 1 GB. Bấm Tạo bản xuất.',
              ),
              step(
                3,
                'Chờ email báo hoàn tất. Trong Tệp → Duyệt → … → Sửa, bật Google Drive đã đăng nhập.',
              ),
              step(
                4,
                'Chọn thư mục Takeout chứa ZIP. Nếu Drive không cho chọn thư mục, chọn từng ZIP hoặc chép vào thư mục riêng trong Tệp.',
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            icon: const Icon(Icons.folder_open),
            label: Text(
              linked ? 'Đổi thư mục Takeout' : 'Liên kết thư mục Takeout',
            ),
            onPressed: busy || repo == null || googleBusy
                ? null
                : () => run('folder'),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.archive_outlined),
            label: const Text('Nhập ZIP một lần'),
            onPressed: busy || repo == null || googleBusy
                ? null
                : () => run('zip'),
          ),
          if (linked)
            TextButton(
              onPressed: busy || googleBusy ? null : () => run('unlink'),
              child: const Text('Ngắt liên kết thư mục'),
            ),
          const Divider(),
          const Text(
            'Nên dùng Wi-Fi. Giữ app mở nếu nhập ZIP một lần. Cần đủ chỗ tạm cho một ZIP và một ảnh hoặc video. Kho hiện giới hạn 1 GiB. Không xóa tệp nguồn hay lưu vào Photos.',
          ),
          const SizedBox(height: 12),
          const Text(
            'App kiểm tra thư mục khi mở và khi iOS cấp thời gian xử lý nền. Tệp ZIP trên Drive chưa được KCT Vault mã hóa. Giữ thư mục riêng tư và gia hạn lịch Takeout sau một năm.',
          ),
        ],
      ),
    ),
  );
}
