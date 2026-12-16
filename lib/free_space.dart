import 'backup.dart';
import 'dart:isolate';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'cloud_status.dart';
import 'github.dart';
import 'remote_library.dart';
import 'sync.dart';

class FreeSpace extends StatefulWidget {
  final bool audit;
  const FreeSpace({super.key, this.audit = false});
  @override
  State<FreeSpace> createState() => _FreeSpaceState();
}

class _FreeSpaceState extends State<FreeSpace> {
  int total = 0, checked = 0, bytes = 0, skipped = 0, unverified = 0;
  final ready = <String, String>{};
  bool busy = false, cancel = false, deleting = false;
  String message =
      'Chỉ kiểm tra các mục đã sao lưu vào kho đang chọn. Quá trình đối chiếu tải lại dữ liệu từ GitHub, nên dùng Wi-Fi.';
  void guard() {
    if (!mounted ||
        cancel ||
        ModalRoute.of(context)?.isCurrent != true ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      throw GitFailure('Đã dừng. Hãy giữ ứng dụng mở trong khi quét.');
    }
  }

  Future<void> inspect(Archive vault) async {
    final ids = catalogIds(vault.snapshot!);
    total = ids.length;
    final failures = <String>[];
    for (final id in ids) {
      guard();
      setState(() => message = 'Đang giải mã và kiểm tra bản gốc trên GitHub…');
      try {
        bytes += await vault.audit(id);
      } on GitFailure catch (e) {
        if (e.status != 404) rethrow;
        failures.add(id);
      } catch (_) {
        failures.add(id);
      }
      checked++;
      unverified = failures.length;
    }
    guard();
    await vault.confirmSnapshot();
    guard();
    message = total == 0
        ? 'Kho chưa có bản sao trong danh mục.'
        : 'Đã xác minh ${checked - unverified} / $total mục. Không xóa ảnh.${failures.isEmpty ? '' : '\nMã chưa xác minh được\n${failures.join("\n")}'}';
  }

  Future<void> scan() async {
    final port = ReceivePort();
    if (!IsolateNameServer.registerPortWithName(port.sendPort, task)) {
      port.close();
      setState(
        () => message =
            'Ứng dụng đang sao lưu. Chờ hoàn tất hoặc tạm dừng rồi quét lại.',
      );
      return;
    }
    setState(() {
      checked = bytes = skipped = unverified = total = 0;
      ready.clear();
      cancel = false;
      busy = true;
      message = 'Đang kiểm tra kho GitHub…';
    });
    try {
      await withArchive((vault) async {
        vault.snapshot = await vault.git.tree();
        await vault.verifyRoot();
        if (widget.audit) {
          await inspect(vault);
          return;
        }
        final paths = await PhotoManager.getAssetPathList(onlyAll: true);
        if (paths.isEmpty) throw GitFailure('Không có ảnh được cấp quyền.');
        final album = paths.first;
        total = await album.assetCountAsync;
        final seen = <String>{};
        for (int page = 0; ; page++) {
          guard();
          final items = await album.getAssetListPaged(page: page, size: 80);
          for (final a in items) {
            guard();
            if (!seen.add(a.id)) continue;
            checked++;
            if (checked % 40 == 0 && mounted) {
              setState(() => message = "Đang quét thư viện…");
            }
            final tag = assetTag(vault.key, a);
            if (await prefs.getBool(tag) != true) {
              skipped++;
              continue;
            }
            if (mounted) {
              setState(() => message = 'Đang xác minh từng khối đã mã hóa…');
            }
            try {
              if (await a.darwin.hasAdjustments || !await safeResource(a)) {
                skipped++;
                continue;
              }
              final id = await processAsset(vault, a);
              final data = await vault.catalog(id);
              final r = RemoteItem(id, data);
              if (r.size <= 0 || r.files.any((f) => f['parts'].isEmpty)) {
                throw FormatException();
              }
              bytes += r.size;
              ready[a.id] = tag;
            } on GitFailure catch (e) {
              if (e.status != 404) rethrow;
              unverified++;
            } catch (_) {
              unverified++;
            }
          }
          if (items.length < 80) break;
        }
        guard();
        if (ready.isEmpty) {
          message = 'Không có mục đủ điều kiện xóa.';
          return;
        }
        if (!mounted) return;
        setState(() => message = 'Đã kiểm tra xong. Chưa xóa mục nào.');
        final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Xóa ${ready.length} mục khỏi Ảnh?'),
            content: SingleChildScrollView(
              child: Text(
                'Đã xác minh ${displaySize(bytes)} bản gốc trong ${vault.git.repo}. Bản trên GitHub được giữ lại.\n\nNếu bật Ảnh iCloud, thao tác này cũng xóa trên iCloud và các thiết bị đồng bộ. Ảnh có thể còn trong Đã xóa gần đây nên dung lượng trống chưa tăng ngay.\n\nChỉ tiếp tục nếu bạn đã lưu khóa khôi phục và có bản sao độc lập.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Hủy'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(
                  'Xóa ${ready.length} mục',
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
        );
        if (yes != true) {
          message = 'Đã hủy. Không xóa mục nào.';
          return;
        }
        guard();
        setState(() => message = 'Đang kiểm tra lần cuối…');
        for (final entry in ready.entries) {
          guard();
          final now = await AssetEntity.fromId(entry.key);
          if (now == null ||
              assetTag(vault.key, now) != entry.value ||
              await now.darwin.hasAdjustments ||
              !await safeResource(now)) {
            throw GitFailure('Thư viện đã thay đổi. Hãy quét lại.');
          }
        }
        await vault.confirmSnapshot();
        await vault.guard();
        guard();
        setState(() => deleting = true);
        final result = await PhotoManager.editor.deleteWithIds(
          ready.keys.toList(),
        );
        final removed = ready.keys.toSet().intersection(result.toSet());
        if (removed.isEmpty) {
          message = 'Photos chưa xác nhận xóa mục nào.';
          return;
        }
        message =
            'Photos đã xác nhận xóa ${removed.length} / ${ready.length} mục. Mở Thư viện → GitHub để xem lại.';
        libraryChanged.value++;
      });
    } catch (e) {
      message = failure(e);
    } finally {
      try {
        if (!widget.audit) await PhotoManager.clearFileCache();
      } catch (_) {}
      IsolateNameServer.removePortNameMapping(task);
      port.close();
      if (mounted) {
        setState(() {
          busy = false;
          deleting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.audit ? 'Kiểm tra kho GitHub' : 'Giải phóng dung lượng',
      ),
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Icon(
            widget.audit
                ? Icons.verified_user_outlined
                : Icons.cleaning_services_outlined,
            size: 54,
            color: Colors.blue,
          ),
          const SizedBox(height: 18),
          Text(
            displaySize(bytes),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.displaySmall,
          ),
          Text(
            widget.audit
                ? 'Dung lượng đã xác minh'
                : 'Ước tính tối đa có thể giải phóng',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          if (busy)
            LinearProgressIndicator(
              value: total == 0 ? null : (checked / total).clamp(0, 1),
            ),
          ListTile(
            title: const Text('Đã quét'),
            trailing: Text('$checked / $total'),
          ),
          ListTile(
            title: Text(widget.audit ? 'Đã xác minh' : 'Đủ điều kiện xóa'),
            trailing: Text(
              '${widget.audit ? checked - unverified : ready.length}',
            ),
          ),
          if (!widget.audit)
            ListTile(
              title: const Text('Chưa sao lưu hoặc cần giữ lại'),
              trailing: Text('$skipped'),
            ),
          ListTile(
            title: const Text('Không xác minh được'),
            trailing: Text('$unverified'),
          ),
          SelectableText(message),
          const SizedBox(height: 16),
          if (!busy)
            FilledButton(
              onPressed: scan,
              child: Text(
                widget.audit
                    ? 'Kiểm tra toàn bộ kho'
                    : 'Quét tất cả ảnh và video',
              ),
            )
          else if (!deleting)
            OutlinedButton(
              onPressed: cancel ? null : () => setState(() => cancel = true),
              child: Text(cancel ? 'Đang dừng…' : 'Dừng quét'),
            ),
          const SizedBox(height: 16),
          if (widget.audit)
            const Text(
              'Chỉ đọc. Kiểm tra tất cả bản gốc còn trong danh mục, kể cả mục không còn trên iPhone. Giữ app mở và dùng Wi-Fi.',
            )
          else
            const Text(
              'Không xóa tự động. Giữ lại mục có chỉnh sửa, ảnh chụp liên tiếp và tài nguyên chưa hỗ trợ. Dung lượng thực tế giải phóng có thể thấp hơn khi iPhone tối ưu bộ nhớ.',
            ),
        ],
      ),
    ),
  );
}
