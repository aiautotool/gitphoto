import 'smart_screen.dart';
import 'smart_store.dart';
import 'gallery.dart' show Thumb, Viewer;
import 'package:flutter/services.dart';
import 'preview_cache.dart';
import 'dart:io';
import 'package:flutter/material.dart' hide Thumb;
import 'package:photo_manager/photo_manager.dart';
import 'package:video_player/video_player.dart';
import 'backup.dart';
import 'cloud_status.dart';
import 'github.dart';
import 'dart:convert';
import 'sync.dart';

String displaySize(int bytes) => bytes >= 1073741824
    ? '${(bytes / 1073741824).toStringAsFixed(2)} GiB'
    : '${(bytes / 1048576).toStringAsFixed(1)} MiB';
String failure(Object e) => e is GitFailure
    ? e.message
    : 'Không thể xác minh dữ liệu. Kiểm tra mạng, khóa và dung lượng trống.';

Set<String> linksFor(Map<String, Object?> flags, String tag) => {
  if (flags[tag] == true)
    if (flags['manifest.$tag'] case final String id) id,
  if (flags['restored.$tag'] case final String id) id,
};

class RemoteItem {
  final String id;
  final Map data;
  RemoteItem(this.id, this.data);
  late final DateTime date = DateTime.parse(data['created']).toLocal();
  String get stamp => '${date.day}/${date.month}/${date.year}';
  String get type => data['type'];
  List get files => data['files'];
  String get name => files.first['name'];
  int get size => files.fold<int>(0, (n, f) => n + (f['size'] as int));
  Future<File> fetch(
    Archive vault,
    Directory dir,
    int i, {
    void Function(int, int)? onProgress,
  }) async {
    final ext = RegExp(
      r'\.[a-zA-Z0-9]{1,8}$',
    ).firstMatch(files[i]['name'])?.group(0);
    final file = File(
      '${dir.path}/original$i${i == 1 ? ".mov" : ext ?? (type == "video" ? ".mov" : ".jpg")}',
    );
    await vault.restoreFile(
      files[i],
      file,
      video: type == 'video' || (type == 'live' && i == 1),
      onProgress: onProgress,
    );
    return file;
  }

  Future<void> save(Archive vault, File? viewed) async {
    final dir = await Directory.systemTemp.createTemp('kcv-restore-');
    try {
      final original =
          viewed != null &&
              await viewed.exists() &&
              await viewed.length() == files.first["size"]
          ? viewed
          : await fetch(vault, dir, 0);
      final video = type == 'live' ? await fetch(vault, dir, 1) : null;
      await vault.guard();
      final AssetEntity restored;
      if (video != null) {
        restored = await PhotoManager.editor.darwin.saveLivePhoto(
          imageFile: original,
          videoFile: video,
          title: 'KCT Vault',
        );
      } else if (type == 'video') {
        restored = await PhotoManager.editor.saveVideo(
          original,
          title: name,
          creationDate: date,
        );
      } else {
        restored = await PhotoManager.editor.saveImageWithPath(
          original.path,
          title: name,
          creationDate: date,
        );
      }
      // A display link never grants eligibility for deletion.
      try {
        await prefs.setString('restored.${assetTag(vault.key, restored)}', id);
      } catch (_) {}
      libraryChanged.value++;
    } finally {
      await dir.delete(recursive: true);
    }
  }
}

Future<void> downloadToPhotos(
  BuildContext context,
  RemoteItem item,
  int repo,
  File? viewed,
) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Lưu vào Ảnh?'),
      content: Text(
        '${item.name} · ${displaySize(item.size)}\nNếu đã có trên máy, Photos có thể tạo thêm một bản.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Tải về'),
        ),
      ],
    ),
  );
  if (yes != true || !context.mounted) return;
  String message = 'Đã lưu vào Ảnh.';
  try {
    await withArchive((v) async {
      if (v.git.identity != repo) throw GitFailure('Kho đã thay đổi.');
      final verified = RemoteItem(item.id, await v.catalog(item.id));
      await verified.save(v, viewed);
    });
  } catch (e) {
    message = failure(e);
  }
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class RemoteLibrary extends StatefulWidget {
  final AssetPathEntity? album;
  final VoidCallback showBackup;
  const RemoteLibrary({super.key, this.album, required this.showBackup});
  @override
  State<RemoteLibrary> createState() => _RemoteLibraryState();
}

class _RemoteLibraryState extends State<RemoteLibrary> {
  final local = <AssetEntity>[];
  final linked = <String>{};
  List<Object> timeline = [];
  void merge() {
    final cloud = entries.where((e) => !linked.contains(e.id)).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final result = <Object>[];
    int next = 0;
    for (final a in local) {
      while (next < cloud.length &&
          cloud[next].date.isAfter(a.createDateTime)) {
        result.add(cloud[next++]);
      }
      result.add(a);
    }
    timeline = result..addAll(cloud.skip(next));
  }

  Future<void> readLocal(String key) async {
    final album = widget.album;
    if (album == null) return;
    final flags = await prefs.getAll();
    final seen = <String>{};
    local.clear();
    linked.clear();
    for (int page = 0; mounted; page++) {
      final batch = await album.getAssetListPaged(page: page, size: 200);
      if (!mounted) return;
      for (final a in batch) {
        if (!seen.add(a.id)) continue;
        local.add(a);
        final tag = assetTag(key, a);
        linked.addAll(linksFor(flags, tag));
      }
      if (page == 0 || batch.length < 200) {
        local.sort((a, b) => b.createDateTime.compareTo(a.createDateTime));
        setState(merge);
      }
      if (batch.length < 200) break;
      await Future<void>.delayed(Duration.zero);
    }
  }

  bool loading = true;
  String message = 'Đang đọc GitHub…';
  int repo = 0;
  final entries = <RemoteItem>[];
  final previews = <String, Uint8List>{};
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      message = 'Đang cập nhật GitHub…';
    });
    try {
      final config = await selected();
      if (config == null) throw GitFailure('Hãy kết nối lại kho GitHub.');
      repo = jsonDecode(config)['id'];
      final key = await store.read(key: 'key.$repo');
      if (key == null) throw GitFailure('Thiếu khóa khôi phục.');
      final localReady = readLocal(key).catchError((Object _) {
        if (mounted) setState(() => message = "Không đọc được ảnh trên máy.");
      });
      if (!mounted) return;
      final cache = await PreviewCache.open(repo, key);
      final known = <String, RemoteItem>{};
      final recent = await cache.index();
      await parallelGrid(recent, (id) async {
        if (!mounted) return;
        final data = await cache.metadata(id);
        if (data == null) return;
        final thumb = await cache.thumb(id);
        if (!mounted) return;
        known[id] = RemoteItem(id, data);
        if (thumb != null) previews[id] = thumb;
        if (known.length == 1 || known.length % 48 == 0) {
          setState(() {
            entries
              ..clear()
              ..addAll(known.values);
            merge();
          });
        }
      });
      if (!mounted) return;
      setState(() {
        entries
          ..clear()
          ..addAll(known.values);
        merge();
      });
      await localReady;
      if (!mounted) return;
      await withArchive((v) async {
        if (v.git.identity != repo || v.key != key) {
          throw GitFailure('Kho đã thay đổi.');
        }
        final tree = await v.git.tree();
        try {
          await (await SmartStore.open(key)).pull(v, tree);
        } catch (_) {
          /* Search can retry without blocking original recovery. */
        }
        final ids = catalogIds(tree);
        final valid = ids.toSet();
        await cache.saveIndex([
          ...recent.where(valid.contains),
          ...valid.difference(recent.toSet()),
        ]);
        known.removeWhere((id, _) => !valid.contains(id));
        previews.removeWhere((id, _) => !valid.contains(id));
        int done = 0, bad = 0;
        void paint() {
          if (!mounted) return;
          setState(() {
            entries
              ..clear()
              ..addAll(known.values);
            merge();
            message = 'Đang cập nhật $done / ${ids.length}';
          });
        }

        paint();
        await parallelGrid(ids, (id) async {
          if (!mounted) return;
          try {
            final item =
                known[id] ?? RemoteItem(id, await cache.loadMetadata(v, id));
            if (!mounted) return;
            known[id] = item;
            if (!previews.containsKey(id)) {
              final path = previewPath(id);
              Uint8List? thumb = await cache.thumb(id);
              if (thumb == null &&
                  tree.containsKey(path.substring('/contents/'.length))) {
                try {
                  thumb = await cache.loadThumb(v.git, id);
                } catch (_) {
                  /* Try the local library. */
                }
              }
              if (thumb == null) {
                thumb = await localPreview(key, item.data);
                if (thumb != null) await cache.saveThumb(id, thumb);
              }
              if (thumb != null) previews[id] = thumb;
            }
          } on GitFailure {
            rethrow;
          } catch (_) {
            if (!known.containsKey(id)) bad++;
          }
          done++;
          if (done <= 6 || done % 12 == 0 || done == ids.length) paint();
        });
        if (!mounted) return;
        entries.sort((a, b) => b.date.compareTo(a.date));
        merge();
        setState(
          () => message =
              '${timeline.length} mục · ${v.git.repo}${bad > 0 ? " · $bad lỗi" : ""}',
        );
        await cache.saveIndex(entries.map((e) => e.id).toList());
        await cache.trim();
      });
    } catch (e) {
      message = '${entries.isEmpty ? "" : "Bản lưu trên máy · "}${failure(e)}';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ListTile(
        title: Text(message, style: const TextStyle(fontSize: 14)),
        trailing: IconButton(
          tooltip: 'Đọc lại GitHub',
          onPressed: loading ? null : load,
          icon: const Icon(Icons.refresh),
        ),
      ),
      if (loading) const LinearProgressIndicator(),
      if (!loading && timeline.isEmpty)
        const Expanded(
          child: Center(child: Text('Chưa có bản sao để hiển thị.')),
        )
      else
        Expanded(
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 170,
              crossAxisSpacing: 3,
              mainAxisSpacing: 3,
            ),
            itemCount: timeline.length,
            itemBuilder: (_, i) {
              final row = timeline[i];
              if (row is AssetEntity) {
                return GestureDetector(
                  key: ValueKey(row.id),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Viewer(
                        items: List.of(local),
                        start: local.indexOf(row),
                        showBackup: widget.showBackup,
                      ),
                    ),
                  ),
                  child: Thumb(key: ValueKey(row.id), asset: row),
                );
              }
              final item = row as RemoteItem;
              final thumb = previews[item.id];
              return InkWell(
                key: ValueKey(item.id),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RemoteViewer(
                      item: item,
                      repo: repo,
                      thumb: thumb,
                      onThumb: (data) {
                        if (mounted) {
                          setState(() => previews[item.id] = data);
                        }
                      },
                    ),
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (thumb != null)
                      Image.memory(thumb, fit: BoxFit.cover, cacheWidth: 320)
                    else
                      ColoredBox(
                        color: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerHighest,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  item.type == 'video'
                                      ? Icons.play_circle
                                      : Icons.photo_outlined,
                                ),
                                Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    const Positioned(
                      top: 4,
                      right: 4,
                      child: CircleAvatar(
                        radius: 12,
                        backgroundColor: Colors.black54,
                        child: Icon(
                          Icons.cloud_outlined,
                          size: 17,
                          color: Colors.white,
                          semanticLabel: 'Bản GitHub',
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        color: Colors.black54,
                        child: Text(
                          '${item.type == "video"
                              ? "▶ "
                              : item.type == "live"
                              ? "LIVE "
                              : ""}${item.stamp}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
    ],
  );
}

class RemoteViewer extends StatefulWidget {
  final RemoteItem item;
  final int repo;
  final Uint8List? thumb;
  final ValueChanged<Uint8List> onThumb;
  const RemoteViewer({
    super.key,
    required this.item,
    required this.repo,
    required this.thumb,
    required this.onThumb,
  });
  @override
  State<RemoteViewer> createState() => _RemoteViewerState();
}

class _RemoteViewerState extends State<RemoteViewer> {
  File? image, viewed;
  double? received;
  Directory? directory;
  VideoPlayerController? player;
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    late final Directory temp;
    try {
      temp = await Directory.systemTemp.createTemp('kcv-view-');
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Không đủ dung lượng để xem.');
      }
      return;
    }
    try {
      await withArchive((v) async {
        if (v.git.identity != widget.repo) throw GitFailure('Kho đã thay đổi.');
        if (!mounted) return;
        final original = await widget.item.fetch(
          v,
          temp,
          0,
          onProgress: (done, total) {
            if (!mounted) throw GitFailure('Đã đóng trình xem.');
            if (widget.item.type == 'video') {
              setState(() => received = done / total);
            }
          },
        );
        if (!mounted) return;
        viewed = original;
        if (widget.thumb == null) {
          try {
            final generated = await filePreview(original, widget.item.type);
            if (generated != null) {
              widget.onThumb(generated);
              await (await PreviewCache.open(
                widget.repo,
                v.key,
              )).saveThumb(widget.item.id, generated);
            }
          } catch (_) {
            /* Preview is optional. */
          }
        }
        if (!mounted) return;
        if (widget.item.type == 'video') {
          final p = VideoPlayerController.file(original);
          player = p;
          await p.initialize();
        } else {
          image = original;
        }
        if (mounted) setState(() => directory = temp);
      });
    } catch (e) {
      if (mounted) setState(() => error = failure(e));
    } finally {
      if (directory == null && await temp.exists()) {
        await temp.delete(recursive: true);
      }
    }
  }

  @override
  void dispose() {
    final dir = directory;
    final file = image;
    final p = player;
    () async {
      await p?.dispose();
      if (file != null) await FileImage(file).evict();
      if (dir != null && await dir.exists()) await dir.delete(recursive: true);
    }();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = player;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          actions: [
            IconButton(
              tooltip: 'Nhãn ảnh',
              icon: const Icon(Icons.sell_outlined),
              onPressed: () =>
                  showTags(context, item: widget.item, thumb: widget.thumb),
            ),
          ],
          title: Text(
            widget.item.data['source'] == 'google'
                ? 'Google Photos · ${widget.item.stamp}'
                : widget.item.stamp,
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: error != null
                      ? Text(
                          error!,
                          style: const TextStyle(color: Colors.white),
                        )
                      : directory == null
                      ? Stack(
                          alignment: Alignment.center,
                          children: [
                            if (widget.thumb != null)
                              Image.memory(
                                widget.thumb!,
                                fit: BoxFit.contain,
                                width: double.infinity,
                              ),
                            Positioned(
                              bottom: 0,
                              left: 0,
                              right: 0,
                              child: LinearProgressIndicator(value: received),
                            ),
                            if (widget.thumb == null)
                              const Padding(
                                padding: EdgeInsets.all(30),
                                child: CircularProgressIndicator(),
                              ),
                          ],
                        )
                      : p == null
                      ? InteractiveViewer(
                          maxScale: 6,
                          child: Image.file(
                            image!,
                            frameBuilder: (context, child, frame, sync) =>
                                frame == null && widget.thumb != null
                                ? Image.memory(
                                    widget.thumb!,
                                    width: double.infinity,
                                    fit: BoxFit.contain,
                                  )
                                : child,
                            fit: BoxFit.contain,
                            errorBuilder: (_, e, s) => const Text(
                              'Không hỗ trợ xem trước. Hãy tải về Ảnh.',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        )
                      : AspectRatio(
                          aspectRatio: p.value.aspectRatio,
                          child: VideoPlayer(p),
                        ),
                ),
              ),
              if (p != null && p.value.isInitialized) ...[
                VideoProgressIndicator(p, allowScrubbing: true),
                ValueListenableBuilder(
                  valueListenable: p,
                  builder: (_, v, child) => IconButton(
                    color: Colors.white,
                    onPressed: v.isPlaying ? p.pause : p.play,
                    icon: Icon(v.isPlaying ? Icons.pause : Icons.play_arrow),
                  ),
                ),
              ],
              Text(
                widget.item.name,
                style: const TextStyle(color: Colors.white70),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  onPressed: busy || (error == null && directory == null)
                      ? null
                      : () async {
                          setState(() => busy = true);
                          await downloadToPhotos(
                            context,
                            widget.item,
                            widget.repo,
                            viewed,
                          );
                          if (mounted) setState(() => busy = false);
                        },
                  icon: const Icon(Icons.download),
                  label: Text(
                    busy
                        ? 'Đang xử lý…'
                        : 'Tải về Ảnh · ${displaySize(widget.item.size)}',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// A cache read never opens an original object or writes to the repository.
Future<Uint8List?> localPreview(String key, Map data) async {
  if (!Platform.isIOS) return null;
  final id = await const MethodChannel('kcv/photos').invokeMethod<String>(
    'preview',
    {
      'seconds': DateTime.parse(data['created']).millisecondsSinceEpoch ~/ 1000,
      'name': data['files'][0]['name'],
    },
  );
  if (id == null) return null;
  final asset = await AssetEntity.fromId(id);
  if (asset == null || await prefs.getBool(assetTag(key, asset)) != true) {
    return null;
  }
  if (asset.createDateTime.toUtc().toIso8601String() != data['created'] ||
      (asset.isLivePhoto ? 'live' : asset.type.name) != data['type']) {
    return null;
  }
  return asset.thumbnailDataWithSize(
    const ThumbnailSize.square(320),
    quality: 80,
  );
}
