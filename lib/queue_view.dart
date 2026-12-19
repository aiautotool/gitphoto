import 'device_plan.dart';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'cloud_status.dart';
import 'sync.dart';
import 'vault_design.dart';

class DeviceQueue extends ChangeNotifier {
  final items = <String, AssetEntity>{};
  final sizes = <String, int>{};
  final states = <String, CloudState>{};
  bool closed = false, loading = true;
  String? error;
  int saved = 0, planned = 0;
  DeviceQueue() {
    progress.addListener(update);
    read();
  }
  @override
  void dispose() {
    closed = true;
    progress.removeListener(update);
    super.dispose();
  }

  void update() {
    final (tag, state) = progress.value;
    if (tag.isNotEmpty) {
      final old = states[tag];
      if (items.containsKey(tag) && old != null && state != old) {
        if (old == CloudState.saved) saved--;
        if (state == CloudState.saved) saved++;
      }
      states[tag] = state;
    }
    if (!closed) notifyListeners();
  }

  Future<void> read() async {
    try {
      final key = await loadSecret();
      if (key == null) {
        error = 'Cần khóa của kho để đọc hàng đợi.';
        return;
      }
      final album = (await PhotoManager.getAssetPathList(
        onlyAll: true,
      )).firstOrNull;
      if (album == null) {
        error = 'Không có ảnh được cấp quyền.';
        return;
      }
      final flags = await prefs.getAll();
      final plan = await DevicePlan.scan(
        album,
        (a) => assetTag(key, a),
        flags,
        stopped: () => closed,
      );
      if (closed) return;
      items.addAll(plan.saved);
      for (final tag in plan.saved.keys) {
        states[tag] = CloudState.saved;
      }
      saved = plan.saved.length;
      planned = plan.total;
      final elapsed = Stopwatch()..start();
      await for (final item in plan.ordered(stopped: () => closed)) {
        if (closed) return;
        final tag = item.tag;
        items[tag] = item.asset;
        sizes[item.asset.id] = item.bytes;
        final state = states[tag] ??= (failedTags.contains(tag)
            ? CloudState.failed
            : CloudState.pending);
        if (state == CloudState.saved) saved++;
        if (items.length == saved + 1 || elapsed.elapsedMilliseconds > 500) {
          elapsed.reset();
          notifyListeners();
        }
      }
    } catch (_) {
      error = 'Chưa đọc được hàng đợi.';
    } finally {
      loading = false;
      if (!closed) update();
    }
  }
}

class QueueSummary extends StatefulWidget {
  final VoidCallback? retry, pause;
  const QueueSummary({super.key, this.retry, this.pause});
  @override
  State<QueueSummary> createState() => _QueueSummaryState();
}

class _QueueSummaryState extends State<QueueSummary> {
  final queue = DeviceQueue();
  @override
  void dispose() {
    queue.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: queue,
    builder: (_, _) {
      final total = queue.planned;
      final ratio = total == 0 ? 0.0 : queue.saved / total;
      final active = queue.items[progress.value.$1];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          if (queue.loading && queue.items.isEmpty)
            const LinearProgressIndicator()
          else if (queue.error != null)
            Text(queue.error!)
          else ...[
            Center(
              child: SizedBox.square(
                dimension: 185,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: ratio,
                      strokeWidth: 13,
                      strokeCap: StrokeCap.round,
                      color: sea,
                      backgroundColor: Theme.of(
                        context,
                      ).colorScheme.surfaceContainerHighest,
                    ),
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FittedBox(
                            child: Text(
                              '${queue.saved} / $total',
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const Text('mục đã sao lưu'),
                          const SizedBox(height: 8),
                          Text(
                            '${(ratio * 100).floor()}%',
                            style: const TextStyle(
                              color: sea,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            if (active != null && progress.value.$2 == CloudState.uploading)
              QueueRow(
                active,
                CloudState.uploading,
                bytes: queue.sizes[active.id],
              ),
            entry(
              Icons.format_list_bulleted,
              'Hàng đợi',
              () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => QueuePage(queue, widget.retry, widget.pause),
                ),
              ),
              detail: queue.loading
                  ? 'Đang xếp ưu tiên · ${queue.items.length} / $total'
                  : '${total - queue.saved} mục còn lại',
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                  ),
                  onPressed: widget.pause,
                  child: const Text('Tạm dừng'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: primary('Đồng bộ ngay', Icons.sync, widget.retry),
              ),
            ],
          ),
          const SizedBox(height: 18),
        ],
      );
    },
  );
}

class QueuePage extends StatelessWidget {
  final DeviceQueue queue;
  final VoidCallback? retry, pause;
  const QueuePage(this.queue, this.retry, this.pause, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: queue,
    builder: (_, _) {
      final buckets = <CloudState, List<AssetEntity>>{
        CloudState.uploading: [],
        CloudState.pending: [],
        CloudState.failed: [],
      };
      for (final item in queue.items.entries) {
        buckets[queue.states[item.key]]?.add(item.value);
      }
      return DefaultTabController(
        length: 3,
        initialIndex: buckets.values.first.isEmpty ? 1 : 0,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Hàng đợi'),
            centerTitle: true,
            bottom: TabBar(
              tabs: [
                for (final pair in buckets.entries.indexed)
                  Tab(
                    text:
                        '${["Đang tải", "Chờ", "Lỗi"][pair.$1]} (${pair.$2.value.length})',
                  ),
              ],
              labelPadding: EdgeInsets.zero,
            ),
          ),
          body: SafeArea(
            child: Column(
              children: [
                if (queue.loading) const LinearProgressIndicator(),
                Expanded(
                  child: TabBarView(
                    children: [
                      for (final e in buckets.entries)
                        e.value.isEmpty
                            ? const Center(child: Text('Không có mục nào'))
                            : ListView.builder(
                                itemCount: e.value.length,
                                itemBuilder: (_, i) => QueueRow(
                                  e.value[i],
                                  e.key,
                                  key: ValueKey(e.value[i].id),
                                  rank: i + 1,
                                  bytes: queue.sizes[e.value[i].id],
                                ),
                              ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: pause == null
                              ? null
                              : () {
                                  Navigator.pop(context);
                                  pause!();
                                },
                          child: const Text('Tạm dừng'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: primary(
                          'Thử lại',
                          Icons.sync,
                          retry == null
                              ? null
                              : () {
                                  Navigator.pop(context);
                                  retry!();
                                },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class QueueRow extends StatelessWidget {
  final AssetEntity asset;
  final CloudState state;
  final int? rank, bytes;
  const QueueRow(this.asset, this.state, {super.key, this.rank, this.bytes});
  @override
  Widget build(BuildContext context) => ListTile(
    trailing: rank == null
        ? null
        : Text(
            '#$rank',
            style: const TextStyle(color: sea, fontWeight: FontWeight.bold),
          ),
    leading: ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox.square(
        dimension: 52,
        child: FutureBuilder(
          future: asset.thumbnailDataWithSize(const ThumbnailSize.square(144)),
          builder: (_, s) => s.data == null
              ? const Icon(Icons.image_outlined)
              : Image.memory(s.data!, fit: BoxFit.cover),
        ),
      ),
    ),
    title: FutureBuilder(
      future: asset.titleAsync,
      builder: (_, s) => Text(
        s.data ?? (asset.type == AssetType.video ? 'Video' : 'Ảnh'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    ),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${asset.createDateTime.day}/${asset.createDateTime.month}/${asset.createDateTime.year} · ${queueSize(bytes, asset.isLivePhoto)}',
        ),
        if (state == CloudState.failed) Text(state.label),
        if (state == CloudState.uploading) const LinearProgressIndicator(),
      ],
    ),
  );
}

String queueSize(int? n, bool live) {
  if (n == null || n <= 0) return 'Chưa rõ dung lượng';
  final unit = n >= 1048576
      ? '${(n / 1048576).toStringAsFixed(2)} MiB'
      : '${(n / 1024).ceil()} KiB';
  return live ? '$unit (ảnh tĩnh)' : unit;
}
