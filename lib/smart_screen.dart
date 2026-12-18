import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:photo_manager/photo_manager.dart';
import 'cloud_status.dart';
import 'gallery.dart' show Viewer;
import 'kcv.dart';
import 'preview_cache.dart';
import 'remote_library.dart';
import 'smart_jobs.dart';
import 'smart_store.dart';
import 'sync.dart';
import 'tags.dart';

const teal = Color(0xff008c95);

class SmartPhoto {
  final String id, name, type;
  final DateTime date;
  final AssetEntity? local;
  final RemoteItem? remote;
  final Labels labels;
  SmartPhoto(
    this.id,
    this.name,
    this.type,
    this.date,
    this.labels,
    this.local,
    this.remote,
  );
  late final index = searchText(name, type, date, labels.tags);
}

Future<SmartStore> currentStore() async {
  final secret = await loadSecret();
  if (secret != null) return SmartStore.open(secret);
  if (await selected() != null) throw const FormatException();
  var local = await store.read(key: 'local.search');
  if (local == null) {
    local = base64Url.encode(randomBytes(32));
    await store.write(key: 'local.search', value: local);
  }
  return SmartStore.open(local);
}

Future<String> localId(SmartStore db, AssetEntity a) async {
  final tag = assetTag(db.key, a);
  return await prefs.getString('manifest.$tag') ?? 'local-$tag';
}

Future<void> showTags(
  BuildContext context, {
  AssetEntity? local,
  RemoteItem? item,
  Uint8List? thumb,
}) async {
  try {
    final db = await currentStore();
    final id = item?.id ?? await localId(db, local!);
    final labels = Labels();
    for (final event in await db.events()) {
      if (event['asset'] == id) labels.apply(event);
    }
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) =>
          TagSheet(db: db, id: id, labels: labels, local: local, thumb: thumb),
    );
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không mở được chỉ mục đã mã hóa.')),
      );
    }
  }
}

class TagSheet extends StatefulWidget {
  final SmartStore db;
  final String id;
  final Labels labels;
  final AssetEntity? local;
  final Uint8List? thumb;
  const TagSheet({
    super.key,
    required this.db,
    required this.id,
    required this.labels,
    this.local,
    this.thumb,
  });
  @override
  State<TagSheet> createState() => _TagSheetState();
}

class _TagSheetState extends State<TagSheet> {
  final input = TextEditingController();
  String message = '', renaming = '';
  bool busy = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> edit(String raw, bool yes) async {
    final name = canonical(raw);
    if (name.isEmpty || busy) return;
    try {
      await widget.db.edit(widget.id, name, yes);
      if (yes && renaming.isNotEmpty && renaming != name) {
        await widget.db.edit(widget.id, renaming, false);
        widget.labels.edits[renaming] = false;
      }
      renaming = '';
      if (mounted) {
        setState(() {
          widget.labels.edits[name] = yes;
          input.clear();
          message = 'Đã lưu nhãn mã hóa trên máy.';
        });
      }
    } catch (_) {
      if (mounted) setState(() => message = 'Không lưu được nhãn.');
    }
  }

  Future<void> analyze() async {
    setState(() {
      busy = true;
      message = 'Đang phân tích…';
    });
    try {
      final thumb = widget.local == null
          ? widget.thumb
          : await localThumb(widget.local!);
      final result = await infer(
        widget.db,
        thumb,
        force: true,
      ).timeout(const Duration(seconds: 5));
      if (result == null) throw const FormatException();
      await widget.db.append(
        widget.id,
        result,
        local: widget.id.startsWith('local-'),
      );
      widget.labels.apply(result);
      message = 'Đã phân tích cục bộ. Nhãn bị từ chối vẫn được giữ ẩn.';
    } catch (_) {
      message =
          'Chưa thể phân tích. Kiểm tra ảnh thu nhỏ, pin và hỗ trợ Vision.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = widget.labels;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Nhãn ảnh', style: Theme.of(context).textTheme.headlineSmall),
          Text(
            labels.status == 'AI_DONE' ? labels.model : 'Chưa phân tích',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Wrap(
            spacing: 6,
            children: [
              for (final tag in labels.tags)
                InputChip(
                  label: Text('#$tag'),
                  onPressed: () => setState(() {
                    renaming = tag;
                    input.text = tag;
                  }),
                  onDeleted: () => edit(tag, false),
                ),
            ],
          ),
          TextField(
            controller: input,
            maxLength: 80,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (v) => edit(v, true),
            decoration: InputDecoration(
              hintText: renaming.isEmpty ? 'Thêm nhãn' : 'Đổi tên nhãn',
              labelText: renaming.isEmpty ? null : 'Đổi #$renaming',
              prefixIcon: renaming.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() {
                        renaming = '';
                        input.clear();
                      }),
                    ),
              suffixIcon: IconButton(
                icon: const Icon(Icons.add_circle_outline),
                onPressed: () => edit(input.text, true),
              ),
            ),
          ),
          for (final tag in labels.suggestions)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('#$tag · ${(100 * labels.scores[tag]!).round()}%'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: () => edit(tag, true),
                    icon: const Icon(Icons.check),
                  ),
                  IconButton(
                    onPressed: () => edit(tag, false),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
          if (message.isNotEmpty) Text(message),
          TextButton.icon(
            onPressed: busy ? null : analyze,
            icon: const Icon(Icons.auto_awesome_outlined),
            label: const Text('Phân tích lại trên máy'),
          ),
          const Text(
            'Nhãn của ảnh đã sao lưu được mã hóa trước khi đồng bộ. Không nhập thông tin sinh trắc học vào nhãn.',
          ),
        ],
      ),
    );
  }
}

class SmartScreen extends StatefulWidget {
  final bool albums;
  final VoidCallback showBackup;
  const SmartScreen({super.key, this.albums = false, required this.showBackup});
  @override
  State<SmartScreen> createState() => _SmartScreenState();
}

class _SmartScreenState extends State<SmartScreen> with WidgetsBindingObserver {
  final search = TextEditingController();
  final rows = <SmartPhoto>[];
  final rules = <String, Map>{};
  late SmartStore db;
  int repo = 0;
  PreviewCache? cache;
  bool loading = true,
      auto = false,
      running = false,
      stop = false,
      hidden = false;
  String note = '', filter = '', activeRule = '';
  Map? status;
  late bool albums = widget.albums;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    stop = true;
    WidgetsBinding.instance.removeObserver(this);
    search.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      stop = true;
      search.clear();
      rows.clear();
      rules.clear();
      filter = '';
      activeRule = '';
      hidden = true;
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed && hidden) {
      hidden = false;
      load();
    }
  }

  int generation = 0;
  bool showHidden = false;
  Future<void> patchRule(String id, Map changes) async {
    final data = Map.of(rules[id]!)
      ..remove('asset')
      ..remove('event')
      ..remove('at')
      ..remove('v');
    await db.append(id, {...data, ...changes});
    if (mounted) await load();
  }

  Future<void> load() async {
    final epoch = ++generation;
    setState(() => loading = true);
    try {
      db = await currentStore();
      final config = await selected();
      repo = config == null ? 0 : jsonDecode(config)['id'];
      cache = repo == 0 ? null : await PreviewCache.open(repo, db.key);
      auto = await prefs.getBool(optInKey(db.key)) ?? false;
      status = await visionStatus();
      final labels = <String, Labels>{};
      final saved = <String, Map>{};
      for (final event in await db.events()) {
        final String id = event['asset'];
        if (event['kind'] == 'rule') {
          saved[id] = event;
        } else {
          (labels[id] ??= Labels()).apply(event);
        }
      }
      final result = <String, SmartPhoto>{};
      final flags = await prefs.getAll();
      final perm = await PhotoManager.getPermissionState(
        requestOption: const PermissionRequestOption(),
      );
      if (perm.hasAccess) {
        final all = await PhotoManager.getAssetPathList(
          onlyAll: true,
          filterOption: FilterOptionGroup(
            imageOption: const FilterOption(needTitle: true),
            videoOption: const FilterOption(needTitle: true),
          ),
        );
        if (all.isNotEmpty) {
          for (
            int page = 0;
            mounted && epoch == generation && !hidden;
            page++
          ) {
            final batch = await all.first.getAssetListPaged(
              page: page,
              size: 100,
            );
            for (final a in batch) {
              final tag = assetTag(db.key, a);
              final id = flags['manifest.$tag'] as String? ?? 'local-$tag';
              result[id] = SmartPhoto(
                id,
                a.title ?? '',
                a.isLivePhoto ? 'live' : a.type.name,
                a.createDateTime,
                labels[id] ?? Labels(),
                a,
                null,
              );
            }
            if (batch.length < 100) break;
          }
        }
      }
      if (cache != null) {
        final ids = await cache!.index();
        await parallelGrid(ids, (id) async {
          if (!mounted || hidden || epoch != generation) return;
          final m = await cache!.metadata(id);
          if (m == null) return;
          final r = RemoteItem(id, m);
          result[id] = SmartPhoto(
            id,
            r.name,
            r.type,
            r.date,
            labels[id] ?? Labels(),
            result[id]?.local,
            r,
          );
        });
      }
      if (!mounted || epoch != generation || hidden) return;
      rows
        ..clear()
        ..addAll(result.values)
        ..sort((a, b) => b.date.compareTo(a.date));
      rules
        ..clear()
        ..addAll(saved)
        ..removeWhere((id, r) => r['deleted'] == true);
    } catch (_) {
      note = 'Không đọc được toàn bộ chỉ mục. Hãy làm mới thư viện GitHub.';
    } finally {
      if (mounted && epoch == generation) setState(() => loading = false);
    }
  }

  Future<Uint8List?> thumb(SmartPhoto p) async {
    if (p.local != null) {
      final t = await localThumb(p.local!);
      if (t != null) return t;
    }
    return cache?.thumb(p.id);
  }

  Future<void> scan({bool all = false}) async {
    setState(() {
      running = true;
      stop = false;
    });
    int done = 0, skipped = 0;
    final todo = rows
        .where((p) => all || p.labels.status != 'AI_DONE')
        .toList();
    try {
      for (final p in todo) {
        if (stop || !mounted) break;
        if ((await visionStatus())?['paused'] != false) {
          note = 'Tạm dừng do pin hoặc nhiệt độ.';
          break;
        }
        final data = await infer(
          db,
          await thumb(p),
          force: all,
        ).timeout(const Duration(seconds: 5), onTimeout: () => null);
        if (stop || !mounted) break;
        if (data != null) {
          await db.append(p.id, data, local: p.id.startsWith('local-'));
          done++;
        } else {
          skipped++;
        }
        if (mounted) {
          setState(
            () =>
                note = 'Đã phân tích $done / ${todo.length} · Bỏ qua $skipped',
          );
        }
      }
    } catch (_) {
      note = 'Đã dừng. Các kết quả đã xử lý được giữ lại.';
    } finally {
      running = false;
      if (mounted && !hidden) await load();
    }
  }

  Future<void> toggle(bool value) async {
    if (value) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Bật gán nhãn tự động?'),
          content: const Text(
            'Apple Vision phân tích ảnh thu nhỏ trên máy. Nhãn và độ tin cậy được mã hóa trước khi gửi vào kho GitHub riêng. Không nhận diện danh tính, không gửi ảnh cho dịch vụ AI.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Đồng ý'),
            ),
          ],
        ),
      );
      if (yes != true) return;
    }
    await prefs.setBool(optInKey(db.key), value);
    if (mounted) setState(() => auto = value);
  }

  Future<void> saveRule({String? id, bool remove = false}) async {
    String title = rules[id]?['title'] ?? '';
    if (!remove) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Lưu album thông minh'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                autofocus: true,
                controller: null,
                decoration: InputDecoration(
                  hintText: title.isEmpty ? 'Tên album' : title,
                ),
                onChanged: (v) => title = v,
                maxLength: 60,
              ),
              Text(
                'Bộ lọc “${search.text}” sẽ được lưu và đồng bộ mã hóa khi bật sao lưu.',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Lưu'),
            ),
          ],
        ),
      );
      if (yes != true || title.trim().isEmpty) return;
    }
    await db.append(id ?? newId(), {
      'kind': 'rule',
      'title': title.trim(),
      'filter': search.text,
      'deleted': remove,
      if (id != null && rules[id]?['exclude'] != null)
        'exclude': rules[id]!['exclude'],
    });
    if (!mounted) return;
    activeRule = '';
    search.clear();
    filter = '';
    albums = true;
    await load();
  }

  Future<void> open(SmartPhoto p) async {
    final t = await thumb(p);
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => p.local != null
            ? Viewer(items: [p.local!], start: 0, showBackup: widget.showBackup)
            : RemoteViewer(
                item: p.remote!,
                repo: repo,
                thumb: t,
                onThumb: (_) {},
              ),
      ),
    );
    if (mounted) await load();
  }

  Widget tile(SmartPhoto p) => FutureBuilder<Uint8List?>(
    future: thumb(p),
    builder: (_, s) => ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: s.data == null
          ? const ColoredBox(
              color: Color(0x1a008c95),
              child: Center(child: Icon(Icons.image_outlined)),
            )
          : Image.memory(s.data!, fit: BoxFit.cover, cacheWidth: 320),
    ),
  );
  void choose(String q, [String id = '']) => setState(() {
    albums = false;
    search.text = q;
    filter = q;
    activeRule = id;
  });
  @override
  Widget build(BuildContext context) {
    if (hidden) return const Scaffold(body: Center(child: Icon(Icons.lock)));
    final groups = <String, List<SmartPhoto>>{};
    for (final p in rows) {
      for (final label in {
        ...p.labels.tags.map((t) => '#$t'),
        p.type == 'video' ? 'video' : 'ảnh',
        '${p.date.year}',
      }) {
        (groups[label] ??= []).add(p);
      }
    }
    final excluded = (rules[activeRule]?['exclude'] as List? ?? []).toSet();
    final match = compileQuery(filter);
    final hits = rows
        .where((p) => !excluded.contains(p.id) && match(p.index))
        .toList();
    final pending = rows.where((p) => p.labels.status != 'AI_DONE').length;
    return Scaffold(
      appBar: AppBar(
        title: Text(albums ? 'Album thông minh' : 'Tìm kiếm'),
        actions: [
          IconButton(
            tooltip: 'Làm mới',
            onPressed: loading || running ? null : load,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: albums ? 'Tìm kiếm' : 'Album thông minh',
            onPressed: () => setState(() => albums = !albums),
            icon: Icon(
              albums ? Icons.search : Icons.auto_awesome_motion_outlined,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (loading) const LinearProgressIndicator(),
                    if (!loading)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        initiallyExpanded:
                            rows.isNotEmpty && pending == rows.length,
                        title: Text(
                          'AI trên máy · ${rows.length - pending}/${rows.length}',
                        ),
                        subtitle: Text(
                          status == null
                              ? 'Không hỗ trợ Vision · Dùng nhãn thủ công'
                              : 'Apple Vision · Phiên bản ${status?['revision']} · ${auto ? "Tự động" : "Thủ công"}',
                        ),
                        children: [
                          const Text(
                            'Mô hình có sẵn trong hệ điều hành. Tìm kiếm không gửi truy vấn ra mạng. Chỉ phân tích ảnh thu nhỏ có sẵn trên máy.',
                          ),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            value: auto,
                            onChanged: status == null || running
                                ? null
                                : toggle,
                            title: const Text('Tự gán nhãn trước khi sao lưu'),
                          ),
                          if (status != null)
                            OutlinedButton(
                              onPressed: running
                                  ? () => stop = true
                                  : pending == 0
                                  ? null
                                  : scan,
                              child: Text(
                                running
                                    ? 'Dừng phân tích'
                                    : 'Phân tích $pending mục còn lại',
                              ),
                            ),
                          if (status != null &&
                              !running &&
                              rows.length > pending)
                            TextButton(
                              onPressed: () => scan(all: true),
                              child: const Text(
                                'Phân tích lại toàn bộ ảnh thu nhỏ',
                              ),
                            ),
                        ],
                      ),
                    if (note.isNotEmpty) Text(note),
                    if (!albums) ...[
                      TextField(
                        controller: search,
                        autocorrect: false,
                        enableSuggestions: false,
                        maxLength: 120,
                        onChanged: (s) => setState(() => filter = s),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: 'Tìm nhãn, tên tệp, năm…',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () => choose(''),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Ví dụ  #biển 2025   ·   chó | mèo   ·   biển -video',
                        style: TextStyle(fontSize: 12),
                      ),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final item in groups.keys)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ActionChip(
                                  label: Text(item),
                                  onPressed: () => choose(item),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Row(
                        children: [
                          Text('${hits.length} mục'),
                          const Spacer(),
                          if (filter.trim().isNotEmpty && !loading)
                            TextButton.icon(
                              onPressed: () => saveRule(
                                id: activeRule.isEmpty ? null : activeRule,
                              ),
                              icon: const Icon(Icons.bookmark_add_outlined),
                              label: Text(
                                activeRule.isEmpty ? 'Lưu album' : 'Sửa album',
                              ),
                            ),
                          if (activeRule.isNotEmpty)
                            IconButton(
                              onPressed: () =>
                                  saveRule(id: activeRule, remove: true),
                              tooltip: 'Xóa quy tắc',
                              icon: const Icon(Icons.delete_outline),
                            ),
                        ],
                      ),
                    ] else ...[
                      if (rules.values.any((r) => r['hidden'] == true))
                        TextButton(
                          onPressed: () =>
                              setState(() => showHidden = !showHidden),
                          child: Text(
                            showHidden ? 'Ẩn lại' : 'Hiện album đã ẩn',
                          ),
                        ),
                      for (final r in rules.entries)
                        if (showHidden || r.value['hidden'] != true)
                          ListTile(
                            trailing: IconButton(
                              tooltip: 'Ẩn hoặc hiện album',
                              icon: Icon(
                                r.value['hidden'] == true
                                    ? Icons.visibility
                                    : Icons.visibility_off_outlined,
                              ),
                              onPressed: () => patchRule(r.key, {
                                'hidden': r.value['hidden'] != true,
                              }),
                            ),
                            leading: const Icon(Icons.bookmark_outline),
                            title: Text(r.value['title']),
                            subtitle: Text(r.value['filter']),
                            onTap: () => choose(r.value['filter'], r.key),
                          ),
                      if (!loading && groups.isEmpty)
                        const Text(
                          'Chưa có ảnh. Mở thư viện GitHub để tải danh mục hoặc cấp quyền Ảnh.',
                        ),
                    ],
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.all(12),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: albums ? 2 : 3,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                ),
                itemCount: albums ? groups.length : hits.length,
                itemBuilder: (_, i) {
                  if (albums) {
                    final e = groups.entries.elementAt(i);
                    return InkWell(
                      onTap: () => choose(e.key),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          tile(e.value.first),
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: Container(
                              width: double.infinity,
                              color: Colors.black54,
                              padding: const EdgeInsets.all(8),
                              child: Text(
                                '${e.key} · ${e.value.length}',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  final p = hits[i];
                  return InkWell(
                    onTap: () => open(p),
                    onLongPress: () async {
                      final t = await thumb(p);
                      if (!context.mounted) return;
                      await showTags(
                        context,
                        local: p.local,
                        item: p.remote,
                        thumb: t,
                      );
                      if (mounted) await load();
                    },
                    child: activeRule.isEmpty
                        ? tile(p)
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              tile(p),
                              Positioned(
                                top: 0,
                                right: 0,
                                child: IconButton.filledTonal(
                                  tooltip: 'Loại khỏi album',
                                  onPressed: () async {
                                    final id = activeRule;
                                    final previous = excluded.toList();
                                    await patchRule(id, {
                                      'exclude': [...previous, p.id],
                                    });
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: const Text(
                                            'Đã loại khỏi album. Ảnh vẫn còn trong kho.',
                                          ),
                                          action: SnackBarAction(
                                            label: 'Hoàn tác',
                                            onPressed: () {
                                              if (mounted &&
                                                  rules.containsKey(id)) {
                                                patchRule(id, {
                                                  'exclude': previous,
                                                });
                                              }
                                            },
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                  icon: const Icon(Icons.remove_circle_outline),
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
