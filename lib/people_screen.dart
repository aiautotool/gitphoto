import 'face_groups.dart';
import 'package:flutter/foundation.dart' show compute;
import 'dart:typed_data';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';
import 'catalog.dart';
import 'kcv.dart';
import 'people_index.dart';
import 'smart_screen.dart';
import 'smart_store.dart';
import 'sync.dart';
import 'tags.dart';

class PeopleScreen extends StatefulWidget {
  final List<SmartPhoto> photos;
  final String vault;
  final Future<Uint8List?> Function(SmartPhoto) thumbnail;
  final Future<void> Function(SmartPhoto) open;
  const PeopleScreen({
    super.key,
    required this.photos,
    required this.vault,
    required this.thumbnail,
    required this.open,
  });
  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen>
    with WidgetsBindingObserver {
  static const device = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  late final scope = fingerprint(widget.vault, 'people/device/v1');
  String get slot => 'people.key.$scope';
  String get enabledKey => 'people.enabled.$scope';
  late final photos = {for (final p in widget.photos) p.id: p};
  PeopleIndex? library;
  bool busy = true, stop = false, enabled = false, hasData = false;
  String status = '', query = '';
  String? group, anchor;
  final search = TextEditingController();
  bool closed = false;
  List<List<String>> clusters = [];
  int generation = 0;
  Future<void> regroup() async {
    final index = library;
    if (index == null || closed) return;
    final token = ++generation;
    final rows = <FacePrint>[];
    final singles = <List<String>>[];
    for (final f in index.samples.values) {
      if (index.links.containsKey(f.id) || index.ignored.contains(f.id)) {
        continue;
      }
      if (index.separated.contains(f.id)) {
        singles.add([f.id]);
        continue;
      }
      rows.add((
        id: f.id,
        asset: f.asset,
        revision: f.revision,
        vector: f.vector,
      ));
    }
    try {
      final groups = await compute(groupPortraits, rows);
      if (!closed && library == index && generation == token) {
        clusters = [...groups, ...singles];
      }
    } catch (_) {
      if (!closed && library == index && generation == token) {
        clusters = [
          for (final f in rows) [f.id],
          ...singles,
        ];
        status = 'Chưa gom được các khuôn mặt.';
      }
    }
  }

  Future<void> review(List<String> ids) async {
    final index = library!;
    final selected = ids.toSet();
    String? target;
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final occupied = {
            for (final f in index.samples.values)
              if (target != null && index.links[f.id] == target) f.asset,
          };
          bool allowed(String id) =>
              target == null ||
              (!occupied.contains(index.samples[id]!.asset) &&
                  !index.rejected.contains('$id/$target'));
          final valid = selected.where(allowed).length;
          return SafeArea(
            child: FractionallySizedBox(
              heightFactor: .8,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    Text(
                      'Có thể cùng một người',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    DropdownButton<String>(
                      isExpanded: true,
                      value: target ?? '',
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Đặt tên mới'),
                        ),
                        for (final e in index.names.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) =>
                          update(() => target = v == '' ? null : v),
                    ),
                    Expanded(
                      child: GridView.builder(
                        itemCount: ids.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                            ),
                        itemBuilder: (_, i) {
                          final id = ids[i], f = index.samples[id]!;
                          return InkWell(
                            onLongPress: () => widget.open(photos[f.asset]!),
                            onTap: !allowed(id)
                                ? null
                                : () => update(() {
                                    if (!selected.add(id)) selected.remove(id);
                                  }),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                portrait(f),
                                Positioned(
                                  right: 1,
                                  bottom: 1,
                                  child: CircleAvatar(
                                    radius: 14,
                                    backgroundColor: !allowed(id)
                                        ? Colors.grey
                                        : selected.contains(id)
                                        ? Colors.teal
                                        : Colors.black54,
                                    child: Icon(
                                      !allowed(id)
                                          ? Icons.block
                                          : selected.contains(id)
                                          ? Icons.check
                                          : Icons.remove,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    if (selected.length < ids.length)
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, 'split'),
                        child: Text(
                          'Tách ${ids.length - selected.length} ảnh bỏ chọn',
                        ),
                      ),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: valid == 0
                            ? null
                            : () {
                                selected.removeWhere((id) => !allowed(id));
                                Navigator.pop(ctx, 'confirm');
                              },
                        child: Text('Xác nhận $valid ảnh'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (action == null || closed) return;
    if (action == 'split') {
      index.separated.addAll(ids.where((id) => !selected.contains(id)));
    } else {
      if (target == null) {
        final name = await askName();
        if (name == null || closed) return;
        target = index.create(name);
      }
      for (final id in selected) {
        index.assign(id, target);
      }
      group = target;
      anchor = null;
    }
    await save();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    closed = true;
    stop = true;
    WidgetsBinding.instance.removeObserver(this);
    clearLibrary();
    search.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && mounted) {
      closed = true;
      stop = true;
      clearLibrary();
      library = null;
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) {
        Navigator.of(context).popUntil((r) => r == route || r.isFirst);
        if (route.isCurrent) Navigator.pop(context);
      }
    }
  }

  Future<Directory> directory() async => Directory(
    '${(await getApplicationSupportDirectory()).path}/people-$scope',
  );
  void clearLibrary() {
    generation++;
    clusters = [];
    final index = library;
    if (index == null) return;
    for (final face in index.samples.values) {
      MemoryImage(face.portrait).evict();
    }
    index.clear();
  }

  void refresh() {
    if (mounted && !closed) setState(() {});
  }

  Future<void> load({bool consent = false}) async {
    busy = true;
    refresh();
    try {
      final folder = await directory();
      hasData = await folder.exists();
      enabled = consent || await prefs.getBool(enabledKey) == true;
      if (!enabled) return;
      var key = await device.read(key: slot);
      if (key == null) {
        if (hasData || !consent) throw const FormatException();
        key = base64Url.encode(randomBytes(32));
        await device.write(key: slot, value: key);
      }
      await folder.create(recursive: true);
      hasData = true;
      if (await vision.invokeMethod<bool>('protect', folder.path) != true) {
        throw const FileSystemException();
      }
      final index = PeopleIndex(folder, key);
      await index.loadGroups();
      for (final p in photos.values) {
        if (closed) return;
        final a = p.local;
        await index.loadAsset(
          p.id,
          previous: a == null ? null : 'local-${assetTag(widget.vault, a)}',
        );
      }
      if (closed) return;
      library = index;
      await prefs.setBool(enabledKey, true);
      status = '';
      await regroup();
    } catch (_) {
      enabled = false;
      status = 'Không mở được dữ liệu Người. Hãy mở khóa iPhone rồi thử lại.';
    } finally {
      busy = false;
      refresh();
    }
  }

  Future<bool> confirm(String title, String body, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action),
            ),
          ],
        ),
      ) ==
      true;
  Future<void> toggle(bool value) async {
    if (value) {
      if (await confirm(
        'Bật Album Người?',
        'Khi bạn bấm quét, Vision tìm các khuôn mặt trên ảnh có sẵn ở máy. App lưu ảnh cắt nhỏ, đặc trưng hình ảnh và tên bạn nhập dưới dạng mã hóa riêng trên iPhone. Không gửi lên GitHub hoặc dịch vụ AI. Bạn tự xác nhận từng người và có thể xóa chỉ mục bất cứ lúc nào.',
        'Đồng ý',
      )) {
        await load(consent: true);
      }
    } else {
      await prefs.setBool(enabledKey, false);
      clearLibrary();
      library = null;
      group = null;
      anchor = null;
      enabled = false;
      search.clear();
      query = '';
      status = 'Đã tắt. Dữ liệu mã hóa vẫn lưu trên máy.';
      refresh();
    }
  }

  Future<void> erase() async {
    if (!await confirm(
      'Xóa chỉ mục Người?',
      'Xóa khóa riêng, ảnh cắt, đặc trưng và tên nhóm trên iPhone này. Giữ nguyên ảnh trong Photos và Vault.',
      'Xóa chỉ mục',
    )) {
      return;
    }
    await toggle(false);
    try {
      await device.delete(key: slot);
      final folder = await directory();
      if (await folder.exists()) await folder.delete(recursive: true);
      hasData = false;
      status = 'Đã xóa dữ liệu Người trên thiết bị này.';
    } catch (_) {
      status = 'Chưa xóa được toàn bộ dữ liệu. Hãy thử lại.';
    }
    refresh();
  }

  Future<void> scan() async {
    final index = library!;
    stop = false;
    busy = true;
    int failed = 0;
    try {
      for (final p in photos.values) {
        if (closed || stop) break;
        if (p.type == 'video' || index.seen.contains(p.id)) continue;
        final state = await visionStatus();
        if (state?['paused'] != false) {
          status = visionPauseReason(state);
          return;
        }
        try {
          final a = p.local;
          Uint8List? bytes;
          if (a != null && await a.isLocallyAvailable()) {
            bytes = await a.thumbnailDataWithSize(
              const ThumbnailSize.square(960),
              quality: 88,
            );
          }
          bytes ??= await widget.thumbnail(p);
          if (bytes == null) {
            failed++;
            continue;
          }
          if (closed || stop) break;
          final results = await vision.invokeListMethod<dynamic>(
            'faces',
            bytes,
          );
          if (closed || stop) break;
          if (results == null) {
            failed++;
            continue;
          }
          final faces = <FaceSample>[];
          for (final m in results) {
            final vector = m['vector'] as Uint8List;
            faces.add(
              FaceSample(
                newId(),
                p.id,
                m['revision'],
                m['image'],
                Float32List.view(Uint8List.fromList(vector).buffer),
              ),
            );
          }
          await index.add(p.id, faces);
        } catch (_) {
          failed++;
        }
        status =
            'Đã quét ${index.seen.length} ảnh · ${index.samples.length} khuôn mặt';
        refresh();
      }
      status =
          '${stop ? "Đã dừng" : "Đã quét"} · ${index.seen.length} ảnh · ${index.samples.length} khuôn mặt · $failed bỏ qua';
    } finally {
      await regroup();
      busy = false;
      refresh();
    }
  }

  Future<String?> askName([String old = '']) async {
    var text = old;
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tên chỉ lưu trên iPhone'),
        content: TextFormField(
          initialValue: old,
          autofocus: true,
          autocorrect: false,
          enableSuggestions: false,
          maxLength: 50,
          onChanged: (v) => text = v.trim(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () {
              if (text.isNotEmpty) Navigator.pop(ctx, text);
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  Future<void> save() async {
    busy = true;
    refresh();
    try {
      await library!.save();
      await regroup();
      status = 'Đã lưu trên iPhone.';
    } catch (_) {
      status = 'Không lưu được thay đổi. Hãy mở lại chỉ mục.';
    }
    busy = false;
    refresh();
  }

  Widget portrait(FaceSample f) => ClipOval(
    child: Image.memory(
      f.portrait,
      width: 64,
      height: 64,
      fit: BoxFit.cover,
      gaplessPlayback: false,
    ),
  );
  Future<void> manage(FaceSample face) async {
    final index = library!;
    final previous = index.links[face.id];
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Center(child: portrait(face)),
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const Text('Xem ảnh'),
              onTap: () => Navigator.pop(ctx, 'open'),
            ),
            ListTile(
              leading: const Icon(Icons.person_add_alt),
              title: const Text('Tạo nhóm mới'),
              onTap: () => Navigator.pop(ctx, 'new'),
            ),
            for (final e in index.names.entries)
              if (e.key != previous)
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text('Chuyển vào ${e.value}'),
                  onTap: () => Navigator.pop(ctx, e.key),
                ),
            if (previous != null)
              ListTile(
                title: const Text('Đặt làm ảnh đại diện'),
                onTap: () => Navigator.pop(ctx, 'cover'),
              ),
            if (previous != null)
              ListTile(
                title: const Text('Tách khỏi nhóm'),
                onTap: () => Navigator.pop(ctx, 'split'),
              ),
            if (previous != null)
              ListTile(
                title: const Text('Tìm khuôn mặt có hình ảnh tương tự'),
                onTap: () => Navigator.pop(ctx, 'similar'),
              ),
            ListTile(
              title: const Text('Bỏ qua khuôn mặt này'),
              onTap: () => Navigator.pop(ctx, 'ignore'),
            ),
          ],
        ),
      ),
    );
    if (action == null || closed) return;
    if (action == 'cover' && previous != null) {
      index.covers[previous] = face.id;
      await save();
      return;
    }
    if (action == 'open') {
      await widget.open(photos[face.asset]!);
      return;
    }
    if (action == 'similar') {
      setState(() {
        group = previous;
        anchor = face.id;
      });
      return;
    }
    if (action == 'ignore') {
      await index.ignore(face.id);
      await regroup();
      await MemoryImage(face.portrait).evict();
      if (anchor == face.id) anchor = null;
      refresh();
      return;
    }
    if (action == 'new') {
      final name = await askName();
      if (name == null || closed) return;
      final id = index.create(name);
      index.assign(face.id, id);
      group = id;
      anchor = face.id;
    } else {
      index.assign(face.id, action == 'split' ? null : action);
      if (anchor == face.id) anchor = null;
    }
    await save();
  }

  Future<void> groupAction(String value) async {
    final index = library!, id = group!;
    if (value == 'rename') {
      final label = await askName(index.names[id]!);
      if (label == null || closed) return;
      index.names[id] = label;
    } else if (value == 'delete') {
      if (!await confirm(
        'Xóa nhóm?',
        'Các khuôn mặt sẽ về mục chưa phân nhóm. Ảnh gốc được giữ nguyên.',
        'Xóa nhóm',
      )) {
        return;
      }
      index.removeGroup(id);
      group = null;
    } else {
      if (!await confirm(
        'Gộp hai nhóm?',
        'Chuyển toàn bộ khuôn mặt từ ${index.names[id]} sang ${index.names[value]} theo xác nhận của bạn.',
        'Gộp',
      )) {
        return;
      }
      index.merge(id, value);
      group = value;
    }
    anchor = null;
    await save();
  }

  @override
  Widget build(BuildContext context) {
    final index = library;
    final current = group;
    final list =
        index?.samples.values
            .where((f) => index.links[f.id] == current)
            .toList() ??
        [];
    final representatives = <String, FaceSample>{};
    final counts = <String, Set<String>>{};
    if (index != null) {
      for (final face in index.samples.values) {
        final id = index.links[face.id];
        if (id == null) continue;
        (counts[id] ??= <String>{}).add(face.asset);
        if (index.covers[id] == face.id || !representatives.containsKey(id)) {
          representatives[id] = face;
        }
      }
    }
    final ref = index?.samples[anchor];
    final similar = ref == null ? <FaceSample>[] : index!.similar(ref);
    return Scaffold(
      appBar: AppBar(title: const Text('Album Người')),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Album Người trên iPhone'),
                      subtitle: const Text('Chỉ trên máy này · Không đồng bộ'),
                      value: enabled,
                      onChanged: busy ? null : toggle,
                    ),
                    if (busy) const LinearProgressIndicator(),
                    if (status.isNotEmpty) Text(status),
                    if (hasData)
                      TextButton(
                        onPressed: busy ? null : erase,
                        child: const Text('Xóa dữ liệu Người trên máy'),
                      ),
                    if (index != null) ...[
                      FilledButton.icon(
                        onPressed: busy ? () => stop = true : scan,
                        icon: Icon(busy ? Icons.pause : Icons.face_outlined),
                        label: Text(busy ? 'Dừng quét' : 'Quét ảnh chưa xử lý'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: search,
                        autocorrect: false,
                        enableSuggestions: false,
                        onChanged: (s) => setState(() => query = fold(s)),
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'Tìm tên đã đặt',
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          ChoiceChip(
                            label: const Text('Tự động'),
                            selected: current == null,
                            onSelected: (_) => setState(() {
                              group = null;
                              anchor = null;
                            }),
                          ),
                          for (final e in index.names.entries)
                            if (fold(e.value).contains(query))
                              ChoiceChip(
                                avatar: representatives[e.key] == null
                                    ? null
                                    : portrait(representatives[e.key]!),
                                showCheckmark: false,
                                label: Text(
                                  '${e.value} · ${counts[e.key]?.length ?? 0} ảnh',
                                ),
                                selected: current == e.key,
                                onSelected: (_) => setState(() {
                                  group = e.key;
                                  anchor = null;
                                }),
                              ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              current == null
                                  ? '${clusters.length} nhóm · ${list.length} khuôn mặt'
                                  : '${index.names[current]} · ${list.length}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          if (current != null)
                            PopupMenuButton<String>(
                              enabled: !busy,
                              onSelected: groupAction,
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                  value: 'rename',
                                  child: Text('Đổi tên'),
                                ),
                                for (final e in index.names.entries)
                                  if (e.key != current)
                                    PopupMenuItem(
                                      value: e.key,
                                      child: Text('Gộp vào ${e.value}'),
                                    ),
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Xóa nhóm'),
                                ),
                              ],
                            ),
                        ],
                      ),
                      if (current != null && list.isNotEmpty)
                        TextButton.icon(
                          onPressed: busy
                              ? null
                              : () => setState(() {
                                  anchor = anchor == null
                                      ? representatives[current]?.id
                                      : null;
                                }),
                          icon: const Icon(Icons.people_outline),
                          label: Text(
                            anchor == null
                                ? 'Tìm ảnh tương tự trong thư viện'
                                : 'Ẩn gợi ý',
                          ),
                        ),
                      if (ref != null && similar.isEmpty)
                        const Text('Không còn gợi ý phù hợp.'),
                      if (similar.isNotEmpty) ...[
                        const Text('Gợi ý'),
                        SizedBox(
                          height: 114,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              for (final f in similar)
                                Column(
                                  children: [
                                    InkWell(
                                      onTap: busy
                                          ? null
                                          : () => widget.open(photos[f.asset]!),
                                      child: portrait(f),
                                    ),
                                    Row(
                                      children: [
                                        IconButton(
                                          onPressed: busy
                                              ? null
                                              : () async {
                                                  index.assign(f.id, current);
                                                  await save();
                                                },
                                          icon: const Icon(Icons.check),
                                          tooltip: 'Đúng người',
                                        ),
                                        IconButton(
                                          onPressed: busy
                                              ? null
                                              : () async {
                                                  index.rejected.add(
                                                    "${f.id}/$current",
                                                  );
                                                  await save();
                                                },
                                          icon: const Icon(Icons.close),
                                          tooltip: 'Không gợi ý lại',
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ],
                      if (list.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 18),
                          child: Text('Chưa có khuôn mặt trong nhóm.'),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 112,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemCount: current == null ? clusters.length : list.length,
                itemBuilder: (_, i) {
                  final ids = current == null ? clusters[i] : [list[i].id];
                  final face = index?.samples[ids.first];
                  if (face == null) return const SizedBox.shrink();
                  return InkWell(
                    onTap: busy
                        ? null
                        : () => ids.length == 1 ? manage(face) : review(ids),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        portrait(face),
                        if (ids.length > 1)
                          Positioned(
                            bottom: 1,
                            right: 1,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.teal.shade700,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Theme.of(
                                    context,
                                  ).scaffoldBackgroundColor,
                                  width: 2,
                                ),
                              ),
                              child: Text(
                                '${ids.length}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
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
        ),
      ),
    );
  }
}
