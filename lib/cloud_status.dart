import 'package:flutter/services.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:photo_manager/photo_manager.dart';
import 'account.dart';
import 'backup.dart';
import 'github.dart';
import 'sync.dart';

Future<String?> selected() async =>
    await store.read(key: 'auto') ?? await store.read(key: 'selected');
Future<String?> loadSecret() async {
  final raw = await selected();
  if (raw == null) return null;
  return store.read(key: 'key.${jsonDecode(raw)['id']}');
}

Future<String?>? cachedSecret;

extension StateStyle on CloudState {
  String get label => switch (this) {
    CloudState.saved => 'Đã sao lưu GitHub',
    CloudState.pending => 'Chưa sao lưu',
    CloudState.failed => 'Chưa xác minh được',
    CloudState.uploading => 'Đang sao lưu',
    CloudState.unknown => 'Chưa rõ trạng thái',
  };
  IconData get symbol => switch (this) {
    CloudState.saved => Icons.cloud_done_rounded,
    CloudState.pending => Icons.cloud_upload_outlined,
    CloudState.failed => Icons.error_outline,
    CloudState.uploading => Icons.sync,
    CloudState.unknown => Icons.help_outline,
  };
  Color get color => switch (this) {
    CloudState.saved => const Color(0xff46e58a),
    CloudState.failed => Colors.orangeAccent,
    CloudState.uploading => Colors.lightBlueAccent,
    _ => Colors.white70,
  };
  Widget get badge => Container(
    padding: const EdgeInsets.all(3),
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.black54,
    ),
    child: Icon(symbol, size: 17, color: color, semanticLabel: label),
  );
}

class CloudMark extends StatefulWidget {
  final AssetEntity asset;
  final bool detail;
  const CloudMark(this.asset, {super.key, this.detail = false});
  @override
  State<CloudMark> createState() => _CloudMarkState();
}

class _CloudMarkState extends State<CloudMark> {
  CloudState state = CloudState.unknown;
  String? tag;
  int epoch = 0;
  bool verifying = false;
  @override
  void initState() {
    super.initState();
    progress.addListener(change);
    read();
  }

  @override
  void dispose() {
    progress.removeListener(change);
    super.dispose();
  }

  @override
  void didUpdateWidget(CloudMark old) {
    super.didUpdateWidget(old);
    if (old.asset.id != widget.asset.id ||
        old.asset.modifiedDateTime != widget.asset.modifiedDateTime) {
      state = CloudState.unknown;
      tag = null;
      read();
    }
  }

  void change() {
    final (id, s) = progress.value;
    if (id.isEmpty) {
      setState(() => state = CloudState.unknown);
      cachedSecret = null;
      read();
    } else if (id == tag) {
      epoch++;
      setState(() => state = s);
    }
  }

  Future<void> read() async {
    final request = ++epoch;
    try {
      final key = await (cachedSecret ??= loadSecret());
      if (!mounted || epoch != request) return;
      tag = key == null ? null : assetTag(key, widget.asset);
      final saved = tag != null && await prefs.getBool(tag!) == true;
      if (mounted && request == epoch) {
        setState(
          () => state = progress.value.$1 == tag
              ? progress.value.$2
              : saved
              ? CloudState.saved
              : CloudState.pending,
        );
      }
    } catch (_) {
      if (mounted && request == epoch) {
        setState(() => state = CloudState.unknown);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.detail) return state.badge;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            state.badge,
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                verifying ? 'Đang đối chiếu GitHub…' : state.label,
                style: const TextStyle(color: Colors.white),
              ),
            ),
            if (verifying)
              const SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else if (state == CloudState.saved && Platform.isIOS)
              IconButton(
                tooltip: 'Xác minh và xóa khỏi Photos',
                onPressed: remove,
                icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> remove() async {
    final a = widget.asset;
    final oldTag = tag;
    bool comparing = false;
    setState(() => verifying = true);
    try {
      await withArchive((vault) async {
        Future<AssetEntity> fresh() async {
          final now = await AssetEntity.fromId(a.id);
          if (now == null ||
              assetTag(vault.key, now) != oldTag ||
              await now.darwin.hasAdjustments) {
            throw GitFailure(
              'Mục đã thay đổi hoặc có chỉnh sửa. Chỉ bản gốc được sao lưu nên không thể xóa.',
            );
          }
          return now;
        }

        vault.snapshot = await vault.git.tree();
        await vault.verifyRoot();
        final now = await fresh();
        comparing = true;
        final id = await processAsset(vault, now);
        final data = await vault.catalog(id);
        comparing = false;
        final size = (data['files'] as List).fold<int>(
          0,
          (sum, f) => sum + (f['size'] as int),
        );
        if (!mounted ||
            widget.asset.id != a.id ||
            ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
        final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Xóa khỏi Ảnh trên iPhone?'),
            content: Text(
              'Đã đối chiếu toàn bộ bản gốc (${(size / 1048576).toStringAsFixed(2)} MiB) với ${vault.git.repo}. Bản mã hóa trên GitHub được giữ lại.\n\nNếu dùng Ảnh iCloud, thao tác này cũng xóa mục trên iCloud và các thiết bị đồng bộ. Dung lượng thực tế giải phóng có thể thấp hơn hoặc chưa thay đổi ngay.\n\nChỉ tiếp tục nếu bạn đã lưu khóa khôi phục và có bản sao độc lập.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Hủy'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text(
                  'Xóa khỏi Ảnh',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
        );
        if (yes != true || !mounted || a.id != widget.asset.id) return;
        await vault.guard();
        await vault.confirmSnapshot();
        await fresh();
        if (!mounted || widget.asset.id != a.id) return;
        if (!await safeResource(a)) {
          throw GitFailure(
            'Mục có tài nguyên bổ sung hoặc không thể xóa an toàn.',
          );
        }
        if (!mounted ||
            widget.asset.id != a.id ||
            ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
        final removed = await PhotoManager.editor.deleteWithIds([a.id]);
        if (!removed.contains(a.id)) {
          throw GitFailure(
            'Photos chưa xác nhận xóa. Bản GitHub vẫn được giữ.',
          );
        }
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
        libraryChanged.value++;
      });
    } catch (e) {
      if (mounted) {
        if (comparing && oldTag != null) {
          await prefs.remove(oldTag);
          progress.value = (oldTag, CloudState.failed);
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                e is GitFailure
                    ? e.message
                    : 'Chưa thể xác minh hoặc xóa. Kiểm tra kết nối và quyền Photos.',
              ),
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => verifying = false);
    }
  }
}

Future<void> withArchive(Future<void> Function(Archive) job) async {
  final client = http.Client();
  try {
    final config = await selected();
    if (config == null) throw GitFailure('Hãy kết nối lại kho GitHub.');
    final settings = jsonDecode(config);
    final key = await store.read(key: 'key.${settings['id']}');
    if (key == null) throw GitFailure('Không tìm thấy khóa khôi phục.');
    final git = GitHub(
      settings['repo'],
      await tokenFor(AccountApi(client)),
      client,
    )..identity = settings['id'];
    final vault = Archive(
      git,
      key,
      () async => await selected() == config,
      readOnly: true,
    );
    await vault.verifyRoot();
    await job(vault);
  } finally {
    client.close();
  }
}

Future<bool> safeResource(AssetEntity a) async {
  if (!Platform.isIOS) return false;
  return await const MethodChannel('kcv/photos').invokeMethod<bool>('safe', {
        'id': a.id,
        'type': a.isLivePhoto ? 'live' : a.type.name,
      }) ==
      true;
}
