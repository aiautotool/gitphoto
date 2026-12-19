import 'dot/bubble.dart';
import 'memories/screen.dart';
export 'vault_lock.dart' show protectApp;
import 'vault_design.dart';
import 'vault_settings.dart';
import 'album_card.dart';
import 'smart_screen.dart';

import 'remote_library.dart';
import 'cloud_status.dart';
import 'sync.dart';
import 'backup_panel.dart';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:video_player/video_player.dart';

typedef VaultBuilder = Widget Function(XFile?);
Widget gallery(VaultBuilder vault) =>
    Platform.isIOS || Platform.isAndroid ? Library(vault: vault) : vault(null);
const blue = Color(0xff007aff);
String duration(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, "0")}';
String day(DateTime d) => '${d.day} tháng ${d.month}, ${d.year}';

class Library extends StatefulWidget {
  final VaultBuilder vault;
  const Library({super.key, required this.vault});
  @override
  State<Library> createState() => _LibraryState();
}

class _LibraryState extends State<Library> with WidgetsBindingObserver {
  final memories = GlobalKey<MemoryShelfState>();
  int tab = 0, version = 0;
  int source = Platform.environment['KCV_OPEN_CLOUD'] == '1' ? 2 : 0;
  bool get remote => source == 2;
  bool configured = false;
  bool loading = true, limited = false, denied = false;
  String? error;
  List<AssetPathEntity> albums = [];
  void showBackup() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() => tab = 2);
  }

  @override
  void initState() {
    super.initState();
    libraryChanged.addListener(reload);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load(true);
    });
  }

  @override
  void dispose() {
    libraryChanged.removeListener(reload);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !loading) load(false);
  }

  void reload() {
    load(false);
  }

  Future<void> load(bool ask) async {
    cachedSecret = null;
    if (!mounted) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final perm = ask
          ? await PhotoManager.requestPermissionExtend()
          : await PhotoManager.getPermissionState(
              requestOption: const PermissionRequestOption(),
            );
      configured = await selected() != null;
      limited = perm == PermissionState.limited;
      denied = !perm.hasAccess;
      albums = denied ? [] : await PhotoManager.getAssetPathList();
      version++;
    } catch (_) {
      error = 'Không đọc được thư viện.';
      albums = [];
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> manage() async {
    if (limited) {
      await PhotoManager.presentLimited();
      if (mounted && !loading) await load(false);
    } else {
      await PhotoManager.openSetting();
    }
  }

  @override
  Widget build(BuildContext context) {
    final root = albums.where((a) => a.isAll).firstOrNull ?? albums.firstOrNull;
    final empty = Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading)
            const CircularProgressIndicator.adaptive()
          else ...[
            Icon(
              denied ? Icons.lock_outline : Icons.photo_library_outlined,
              size: 56,
              color: Colors.grey,
            ),
            const SizedBox(height: 14),
            Text(
              error ??
                  (denied
                      ? 'Cho phép truy cập Ảnh để xem thư viện'
                      : 'Chưa có ảnh hoặc video'),
            ),
            TextButton(
              onPressed: denied || limited ? manage : () => load(true),
              child: Text(
                denied
                    ? 'Mở Cài đặt'
                    : limited
                    ? 'Chọn thêm ảnh'
                    : 'Tải lại',
              ),
            ),
          ],
        ],
      ),
    );
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Column(
              children: [
                if (tab != 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 6, 12, 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Brand(section: tab == 2 ? '' : 'Quản lý'),
                        ),
                        if (tab == 2)
                          const Row(
                            children: [
                              Icon(Icons.lock_outline, size: 16),
                              SizedBox(width: 4),
                              Text(
                                'Mã hóa đầu cuối',
                                style: TextStyle(fontSize: 12),
                              ),
                            ],
                          )
                        else if (tab == 1)
                          IconButton(
                            tooltip: 'Cài đặt',
                            onPressed: () => setState(() => tab = 3),
                            icon: const Icon(Icons.settings_outlined),
                          ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 10, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          ['Thư viện', 'Album', 'Sao lưu', 'Cài đặt'][tab],
                          style: const TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1.2,
                          ),
                        ),
                      ),
                      if (tab == 1)
                        IconButton(
                          tooltip: 'Tìm ảnh',
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  SmartScreen(showBackup: showBackup),
                            ),
                          ),
                          icon: const Icon(Icons.search, color: teal),
                        ),
                      if (tab < 2)
                        IconButton(
                          tooltip: tab == 1
                              ? 'Album thông minh'
                              : 'Tìm kiếm trên máy',
                          icon: Icon(
                            tab == 1
                                ? Icons.auto_awesome_motion_outlined
                                : Icons.search,
                            color: teal,
                          ),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => SmartScreen(
                                albums: tab == 1,
                                showBackup: showBackup,
                              ),
                            ),
                          ),
                        ),
                      if (limited && tab < 2 && !(tab == 0 && remote))
                        TextButton(
                          onPressed: manage,
                          child: const Text('Chọn thêm'),
                        ),
                      if (tab < 2 && !(tab == 0 && remote))
                        IconButton(
                          tooltip: 'Tải lại',
                          onPressed: loading ? null : () => load(false),
                          icon: const Icon(Icons.refresh_rounded, color: blue),
                        ),
                    ],
                  ),
                ),
                if (tab == 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                    child: SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: [
                        const ButtonSegment(value: 0, label: Text('Tất cả')),
                        ButtonSegment(
                          value: 1,
                          icon: const Icon(Icons.phone_iphone),
                          label: Text(Platform.isIOS ? 'iPhone' : 'Thiết bị'),
                        ),
                        const ButtonSegment(
                          value: 2,
                          icon: Icon(Icons.cloud_outlined),
                          label: Text('GitHub'),
                        ),
                      ],
                      selected: {source},
                      onSelectionChanged: (v) =>
                          setState(() => source = v.first),
                    ),
                  ),
                if (tab == 0 && !remote)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 3,
                      children: [
                        for (final pair in [
                          (CloudState.saved, 'Đã sao lưu'),
                          (CloudState.pending, 'Chưa sao lưu'),
                          (CloudState.uploading, 'Đang tải'),
                          (CloudState.failed, 'Lỗi'),
                        ])
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              pair.$1.badge,
                              const SizedBox(width: 3),
                              Text(
                                pair.$2,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                MemoryShelf(
                  key: memories,
                  backup: showBackup,
                  visible: tab == 0,
                ),
                Expanded(
                  child: IndexedStack(
                    index: tab,
                    children: [
                      if ((remote || (source == 0 && configured)) && tab == 0)
                        RemoteLibrary(
                          key: ValueKey((version, source)),
                          album: remote ? null : root,
                          showBackup: showBackup,
                        )
                      else if (root == null)
                        empty
                      else
                        Grid(
                          key: ValueKey(version),
                          album: root,
                          showBackup: showBackup,
                        ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: root == null
                                ? empty
                                : GridView.builder(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      2,
                                      16,
                                      18,
                                    ),
                                    gridDelegate:
                                        const SliverGridDelegateWithMaxCrossAxisExtent(
                                          maxCrossAxisExtent: 250,
                                          childAspectRatio: .69,
                                          crossAxisSpacing: 12,
                                          mainAxisSpacing: 16,
                                        ),
                                    itemCount: albums.length,
                                    itemBuilder: (_, i) {
                                      final a = albums[i];
                                      final name = a.isAll
                                          ? 'Tất cả ảnh'
                                          : a.name;
                                      return AlbumCard(
                                        title: name,
                                        icon: a.isAll
                                            ? Icons.photo_library_outlined
                                            : Icons.folder_outlined,
                                        open: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => Scaffold(
                                              appBar: AppBar(title: Text(name)),
                                              body: SafeArea(
                                                child: Grid(
                                                  album: a,
                                                  showBackup: showBackup,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        cover: FutureBuilder(
                                          future: a.getAssetListPaged(
                                            page: 0,
                                            size: 1,
                                          ),
                                          builder: (_, s) {
                                            final cover = s.data?.firstOrNull;
                                            return cover == null
                                                ? const ColoredBox(
                                                    color: Color(0x16008c95),
                                                    child: Icon(
                                                      Icons.folder_outlined,
                                                    ),
                                                  )
                                                : Thumb(
                                                    asset: cover,
                                                    key: ValueKey(cover.id),
                                                  );
                                          },
                                        ),
                                        count: FutureBuilder(
                                          future: a.assetCountAsync,
                                          builder: (_, s) =>
                                              Text('${s.data ?? "…"} mục'),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: teal,
                                foregroundColor: Colors.white,
                                minimumSize: const Size.fromHeight(48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(15),
                                ),
                              ),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => SmartScreen(
                                    showBackup: showBackup,
                                    creating: true,
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.add),
                              label: const Text(
                                'Thêm album',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      BackupPanel(
                        visible: tab == 2,
                        showBackup: showBackup,
                        onSetup: () {
                          if (mounted) {
                            setState(() => tab = 2);
                          }
                        },
                      ),
                      if (tab == 3)
                        VaultSettings(
                          memories: () => memories.currentState?.open(),
                          backup: showBackup,
                          smart: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => SmartScreen(
                                showBackup: showBackup,
                                albums: true,
                              ),
                            ),
                          ),
                          advanced: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => widget.vault(null),
                            ),
                          ),
                          permission: denied
                              ? 'Chưa cấp quyền'
                              : limited
                              ? 'Ảnh được chọn'
                              : 'Quản lý trong cài đặt hệ thống',
                        )
                      else
                        const SizedBox.shrink(),
                    ],
                  ),
                ),
              ],
            ),
            DotBubble(
              open: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      SmartScreen(showBackup: showBackup, dotFirst: true),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        elevation: 0,
        selectedItemColor: sea,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold),
        currentIndex: tab,
        onTap: (i) => setState(() => tab = i),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.photo_library_outlined),
            label: 'Thư viện',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.collections_bookmark_outlined),
            label: 'Album',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.cloud_outlined),
            label: 'Sao lưu',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings_outlined),
            label: 'Cài đặt',
          ),
        ],
      ),
    );
  }
}

class Grid extends StatefulWidget {
  final AssetPathEntity album;
  final VoidCallback showBackup;
  const Grid({super.key, required this.album, required this.showBackup});
  @override
  State<Grid> createState() => _GridState();
}

class _GridState extends State<Grid> {
  final assets = <AssetEntity>[];
  final dates = <int>[];
  int columns = 3, page = 0;
  bool done = false, busy = false, failed = false;
  @override
  void initState() {
    super.initState();
    scroll.addListener(() {
      if (scroll.position.extentAfter < 750 && !failed) more();
    });
    more();
  }

  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> more() async {
    if (done || busy) return;
    busy = true;
    try {
      final list = await widget.album.getAssetListPaged(page: page, size: 120);
      if (!mounted) return;
      for (final a in list) {
        if (assets.isEmpty ||
            !DateUtils.isSameDay(
              assets.last.createDateTime,
              a.createDateTime,
            )) {
          dates.add(assets.length);
        }
        assets.add(a);
      }
      page++;
      done = list.length < 120;
      failed = false;
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    if (assets.isEmpty && done) return const Center(child: Text('Album trống'));
    return CustomScrollView(
      controller: scroll,
      slivers: [
        for (int group = 0; group < dates.length; group++) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      day(assets[dates[group]].createDateTime),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  if (group == 0)
                    GestureDetector(
                      onTap: () => setState(
                        () => columns = columns == 3
                            ? 5
                            : columns == 5
                            ? 2
                            : 3,
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8),
                        child: Icon(
                          Icons.grid_view_rounded,
                          color: blue,
                          size: 22,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 2,
              mainAxisSpacing: 2,
            ),
            itemCount:
                (group + 1 < dates.length ? dates[group + 1] : assets.length) -
                dates[group],
            itemBuilder: (_, index) {
              final i = dates[group] + index;
              final a = assets[i];
              return GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => Viewer(
                      items: List.of(assets),
                      start: i,
                      showBackup: widget.showBackup,
                    ),
                  ),
                ),
                child: Thumb(key: ValueKey(a.id), asset: a),
              );
            },
          ),
        ],
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: failed
                  ? TextButton(
                      onPressed: more,
                      child: const Text('Thử tải lại'),
                    )
                  : done
                  ? Text(
                      '${assets.length} mục',
                      style: const TextStyle(color: Colors.grey),
                    )
                  : busy
                  ? const CircularProgressIndicator.adaptive()
                  : TextButton(onPressed: more, child: const Text('Xem thêm')),
            ),
          ),
        ),
      ],
    );
  }
}

class Thumb extends StatefulWidget {
  final AssetEntity asset;
  const Thumb({super.key, required this.asset});
  @override
  State<Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<Thumb> {
  late final image = widget.asset.thumbnailDataWithSize(
    const ThumbnailSize.square(400),
  );
  @override
  Widget build(BuildContext context) {
    final a = widget.asset;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: Colors.grey.withValues(alpha: .16),
          child: FutureBuilder<Uint8List?>(
            future: image,
            builder: (_, s) => s.data != null
                ? Image.memory(s.data!, fit: BoxFit.cover)
                : s.connectionState == ConnectionState.done
                ? const Icon(Icons.cloud_off_outlined)
                : const SizedBox.shrink(),
          ),
        ),
        Positioned(top: 4, right: 4, child: CloudMark(a)),
        if (a.isFavorite)
          const Positioned(
            bottom: 5,
            left: 5,
            child: Icon(
              Icons.favorite,
              color: Colors.white,
              size: 16,
              shadows: [Shadow(blurRadius: 4)],
            ),
          ),
        if (a.isLivePhoto)
          const Positioned(
            top: 5,
            left: 5,
            child: Icon(
              Icons.motion_photos_on,
              color: Colors.white,
              size: 18,
              shadows: [Shadow(blurRadius: 4)],
            ),
          ),
        if (a.type == AssetType.video)
          Positioned(
            right: 5,
            bottom: 4,
            child: Text(
              duration(a.duration),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                shadows: [Shadow(blurRadius: 4)],
              ),
            ),
          ),
      ],
    );
  }
}

class Viewer extends StatefulWidget {
  final List<AssetEntity> items;
  final int start;
  final VoidCallback showBackup;
  const Viewer({
    super.key,
    required this.items,
    required this.start,
    required this.showBackup,
  });
  @override
  State<Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<Viewer> {
  late final controller = PageController(initialPage: widget.start);
  late int current = widget.start;
  bool zoom = false;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.items[current];
    return Scaffold(
      backgroundColor: Colors.black,
      bottomNavigationBar: CloudMark(a, key: ValueKey(a.id), detail: true),
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        centerTitle: true,
        title: Text(
          day(a.createDateTime),
          style: const TextStyle(fontSize: 17),
        ),
        actions: [
          IconButton(
            tooltip: 'Nhãn ảnh',
            icon: const Icon(Icons.sell_outlined),
            onPressed: () => showTags(context, local: a),
          ),
          IconButton(
            tooltip: 'Mở sao lưu tự động',
            onPressed: widget.showBackup,
            icon: const Icon(Icons.cloud_upload_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: PageView.builder(
          controller: controller,
          physics: zoom ? const NeverScrollableScrollPhysics() : null,
          itemCount: widget.items.length,
          onPageChanged: (i) => setState(() => current = i),
          itemBuilder: (_, i) {
            final item = widget.items[i];
            if (item.type == AssetType.video) {
              return i == current
                  ? Movie(key: ValueKey(item.id), asset: item)
                  : Thumb(asset: item);
            }
            return Photo(
              asset: item,
              onZoom: (z) {
                if (current == i && zoom != z) setState(() => zoom = z);
              },
            );
          },
        ),
      ),
    );
  }
}

class Photo extends StatefulWidget {
  final AssetEntity asset;
  final ValueChanged<bool> onZoom;
  const Photo({super.key, required this.asset, required this.onZoom});
  @override
  State<Photo> createState() => _PhotoState();
}

class _PhotoState extends State<Photo> {
  late final image = Platform.isIOS
      ? widget.asset.thumbnailDataWithOption(
          ThumbnailOption.ios(
            size: const ThumbnailSize.square(3000),
            resizeContentMode: ResizeContentMode.fit,
            quality: 95,
          ),
        )
      : widget.asset.thumbnailDataWithSize(
          const ThumbnailSize.square(3000),
          quality: 95,
        );
  final transform = TransformationController();
  @override
  void dispose() {
    transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: image,
    builder: (_, s) {
      if (s.data == null) return unavailable(s.connectionState);
      return GestureDetector(
        onDoubleTap: () {
          final enlarge = transform.value.getMaxScaleOnAxis() <= 1;
          transform.value = enlarge
              ? Matrix4.diagonal3Values(2, 2, 1)
              : Matrix4.identity();
          widget.onZoom(enlarge);
        },
        child: InteractiveViewer(
          alignment: Alignment.center,
          transformationController: transform,
          maxScale: 6,
          onInteractionEnd: (_) =>
              widget.onZoom(transform.value.getMaxScaleOnAxis() > 1.01),
          child: Image.memory(s.data!, fit: BoxFit.contain),
        ),
      );
    },
  );
}

Widget unavailable(ConnectionState state) => Center(
  child: state == ConnectionState.done
      ? const Text(
          'Không mở được mục này. Kiểm tra iCloud.',
          style: TextStyle(color: Colors.white),
        )
      : const CircularProgressIndicator(),
);

class Movie extends StatefulWidget {
  final AssetEntity asset;
  const Movie({super.key, required this.asset});
  @override
  State<Movie> createState() => _MovieState();
}

class _MovieState extends State<Movie> {
  VideoPlayerController? player;
  late final ready = init();
  Future<bool> init() async {
    final file = await widget.asset.file;
    if (file == null || !mounted) return false;
    final p = player = VideoPlayerController.file(file);
    await p.initialize();
    return true;
  }

  @override
  void dispose() {
    player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: ready,
    builder: (_, s) {
      if (s.data != true) return unavailable(s.connectionState);
      final p = player!;
      return Column(
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: p.value.aspectRatio,
                child: VideoPlayer(p),
              ),
            ),
          ),
          VideoProgressIndicator(
            p,
            allowScrubbing: true,
            padding: const EdgeInsets.all(12),
          ),
          ValueListenableBuilder(
            valueListenable: p,
            builder: (_, v, child) => IconButton(
              color: Colors.white,
              iconSize: 36,
              onPressed: v.isPlaying ? p.pause : p.play,
              icon: Icon(v.isPlaying ? Icons.pause : Icons.play_arrow),
            ),
          ),
        ],
      );
    },
  );
}
