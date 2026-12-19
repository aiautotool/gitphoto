import 'app/ocr.dart';
import 'dart:async';
import 'app/navigation.dart';
import 'memories/library.dart';
import 'app/context_card.dart';
import 'tags.dart';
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
  final memory = ValueNotifier<MemoryLibrary?>(null);
  bool usedDot = false;
  void selectTab(int i) {
    setState(() {
      tab = i;
      if (i == 3) usedDot = true;
    });
  }

  void settings() => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Cài đặt')),
        body: SafeArea(
          child: VaultSettings(
            memories: () {
              Navigator.pop(context);
              selectTab(2);
            },
            backup: showBackup,
            smart: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    SmartScreen(showBackup: showBackup, albums: true),
              ),
            ),
            advanced: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => widget.vault(null)),
            ),
            permission: denied
                ? 'Chưa cấp quyền'
                : limited
                ? 'Ảnh được chọn'
                : 'Quản lý trong cài đặt hệ thống',
          ),
        ),
      ),
    ),
  );

  int source = Platform.environment['KCV_OPEN_CLOUD'] == '1' ? 2 : 0;
  bool get remote => source == 2;
  bool configured = false;
  bool loading = true, limited = false, denied = false;
  String? error;
  List<AssetPathEntity> albums = [];
  void showBackup() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    selectTab(4);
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
    memory.dispose();
    libraryChanged.removeListener(reload);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _ThumbState.cache.clear();
    if (state == AppLifecycleState.resumed && !loading) load(false);
  }

  void reload() {
    load(false);
  }

  Future<void> load(bool ask) async {
    _ThumbState.cache.clear();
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
                if (tab != 2 && tab != 3)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 6, 12, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            ['Ảnh', 'Bộ sưu tập', '', '', 'Vault'][tab],
                            style: heading,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (tab < 2)
                          IconButton(
                            tooltip: 'Tìm ảnh',
                            icon: const Icon(Icons.search_rounded),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    SmartScreen(showBackup: showBackup),
                              ),
                            ),
                          ),
                        if (tab == 1)
                          IconButton(
                            tooltip: 'Album thông minh',
                            icon: Icon(
                              Icons.auto_awesome_outlined,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => SmartScreen(
                                  albums: true,
                                  showBackup: showBackup,
                                ),
                              ),
                            ),
                          ),
                        if (tab < 2 && !remote)
                          PopupMenuButton<String>(
                            tooltip: 'Tùy chọn thư viện',
                            onSelected: (v) {
                              if (v == 'more') {
                                manage();
                              } else {
                                load(false);
                              }
                            },
                            itemBuilder: (_) => [
                              if (limited)
                                const PopupMenuItem(
                                  value: 'more',
                                  child: Text('Chọn thêm ảnh'),
                                ),
                              const PopupMenuItem(
                                value: 'refresh',
                                child: Text('Tải lại'),
                              ),
                            ],
                          ),
                        if (tab == 4 || tab == 0)
                          IconButton(
                            tooltip: 'Cài đặt',
                            onPressed: settings,
                            icon: const Icon(Icons.settings_outlined),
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
                if (tab == 0 &&
                    !remote &&
                    MediaQuery.sizeOf(context).height > 550)
                  ContextCard(memory: memory, backup: showBackup),
                Expanded(
                  child: IndexedStack(
                    index: tab,
                    children: [
                      if (remote || (source == 0 && configured))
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
                          SizedBox(
                            height: 52,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              children: [
                                for (final q in [
                                  'Chưa sao lưu',
                                  'Ảnh trùng trong Vault',
                                  'Chưa phân loại',
                                  'Video',
                                  'Tháng trước',
                                ])
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ActionChip(
                                      label: Text(q),
                                      onPressed: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => SmartScreen(
                                            showBackup: showBackup,
                                            initialQuery: q,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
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
                      MemoryShelf(
                        key: memories,
                        backup: showBackup,
                        visible: true,
                        asTab: true,
                        onModel: (model) {
                          if (mounted) memory.value = model;
                        },
                      ),
                      if (usedDot)
                        SmartScreen(
                          showBackup: showBackup,
                          dotFirst: true,
                          embedded: true,
                        )
                      else
                        const SizedBox.shrink(),
                      BackupPanel(
                        visible: tab == 4,
                        showBackup: showBackup,
                        onSetup: () {
                          if (mounted) selectTab(4);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (tab < 2) DotBubble(open: () => selectTab(3)),
          ],
        ),
      ),
      bottomNavigationBar: GlassNavigation(current: tab, select: selectTab),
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
              crossAxisCount: (MediaQuery.sizeOf(context).width / 165)
                  .floor()
                  .clamp(columns, 10),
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
  static final cache = <String, Future<Uint8List?>>{};
  String get identity =>
      '${widget.asset.id}/${widget.asset.modifiedDateTime.millisecondsSinceEpoch}';
  Future<Uint8List?> thumbnail() {
    final id = identity;
    final result =
        cache.remove(id) ??
        widget.asset.thumbnailDataWithSize(const ThumbnailSize.square(400));
    cache[id] = result;
    while (cache.length > 100) {
      cache.remove(cache.keys.first);
    }
    return result;
  }

  late Future<Uint8List?> image = thumbnail();
  @override
  void didUpdateWidget(Thumb old) {
    super.didUpdateWidget(old);
    if (old.asset.id != widget.asset.id ||
        old.asset.modifiedDateTime != widget.asset.modifiedDateTime) {
      image = thumbnail();
    }
  }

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
  bool zoom = false, chrome = true;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) arm();
    });
  }

  void arm() {
    timer?.cancel();
    if (MediaQuery.accessibleNavigationOf(context) ||
        MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    timer = Timer(const Duration(seconds: 4), () {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        setState(() => chrome = false);
      }
    });
  }

  Future<void> details() async {
    timer?.cancel();
    final item = widget.items[current];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                day(item.createDateTime),
                style: Theme.of(sheet).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              FutureBuilder(
                future: item.fileSize,
                builder: (_, v) => Text(
                  [
                    '${item.width} × ${item.height}',
                    if (v.hasData && v.data! > 0) displaySize(v.data!),
                    if (item.type == AssetType.video) duration(item.duration),
                  ].join(' · '),
                ),
              ),
              const Divider(height: 28),
              ListTile(
                leading: const Icon(Icons.sell_outlined),
                title: const Text('Nhãn và gợi ý AI'),
                onTap: () {
                  Navigator.pop(sheet);
                  showTags(context, local: item);
                },
              ),
              if (Platform.isIOS && item.type == AssetType.image)
                ListTile(
                  leading: const Icon(Icons.text_snippet_outlined),
                  title: const Text('Đọc chữ trong ảnh'),
                  onTap: () => showPhotoText(sheet, item),
                ),
              ListTile(
                leading: const Icon(Icons.calendar_today_outlined),
                title: const Text('Xem ảnh cùng ngày'),
                onTap: () {
                  Navigator.pop(sheet);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SmartScreen(
                        showBackup: widget.showBackup,
                        initialQuery: scopedQuery(
                          '',
                          'a',
                          item.createDateTime,
                          item.createDateTime,
                        ),
                      ),
                    ),
                  );
                },
              ),
              ColoredBox(
                color: Colors.black,
                child: CloudMark(item, detail: true),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted) arm();
  }

  @override
  void dispose() {
    timer?.cancel();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.items[current];
    return Scaffold(
      backgroundColor: Colors.black,
      bottomNavigationBar: Offstage(
        offstage: !chrome,
        child: CloudMark(a, key: ValueKey(a.id), detail: true),
      ),
      appBar: !chrome
          ? null
          : AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              centerTitle: true,
              title: Text(
                day(a.createDateTime),
                style: const TextStyle(fontSize: 17),
              ),
              actions: [
                IconButton(
                  tooltip: 'Thông tin ảnh',
                  icon: const Icon(Icons.info_outline),
                  onPressed: details,
                ),
                IconButton(
                  tooltip: 'Mở sao lưu tự động',
                  onPressed: widget.showBackup,
                  icon: const Icon(Icons.cloud_upload_outlined),
                ),
              ],
            ),
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(() => chrome = !chrome);
          arm();
        },
        onVerticalDragEnd: zoom
            ? null
            : (event) {
                if ((event.primaryVelocity ?? 0) < -150) details();
              },
        child: PageView.builder(
          controller: controller,
          physics: zoom ? const NeverScrollableScrollPhysics() : null,
          itemCount: widget.items.length,
          onPageChanged: (i) {
            setState(() {
              current = i;
              chrome = true;
              zoom = false;
            });
            arm();
          },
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
