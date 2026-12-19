import 'app/search_service.dart';
import 'dot/screen.dart';
import 'dot/intent.dart';
import 'vault_design.dart';
import 'album_card.dart';
import 'dart:io';
import 'people_screen.dart';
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
      message = 'Đã phân tích.';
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
  final String? initialQuery;
  final bool albums, creating, dotFirst, embedded;
  final VoidCallback showBackup;
  const SmartScreen({
    super.key,
    this.initialQuery,
    this.albums = false,
    this.creating = false,
    this.dotFirst = false,
    this.embedded = false,
    required this.showBackup,
  });
  @override
  State<SmartScreen> createState() => _SmartScreenState();
}

class _SmartScreenState extends State<SmartScreen> with WidgetsBindingObserver {
  final search = TextEditingController();
  final rows = <SmartPhoto>[];
  final rules = <String, Map>{};
  final backed = <String>{};
  late SmartStore db;
  int repo = 0;
  PreviewCache? cache;
  bool indexReady = false;
  bool loading = true,
      auto = false,
      running = false,
      stop = false,
      hidden = false;
  String note = '', filter = '', activeRule = '';
  Map? status;
  late bool albums = widget.albums;
  late bool dotFirst = widget.dotFirst;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.initialQuery != null) choose(widget.initialQuery!);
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
      recent.clear();
      range = null;
      media = "a";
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
  bool showHidden = false, tools = false;
  String media = 'a';
  DateTimeRange? range;
  final recent = <String>[];
  String get query => scopedQuery(filter, media, range?.start, range?.end);
  String dateLabel(DateTime d) =>
      '${d.day.toString().padLeft(2, "0")}/${d.month.toString().padLeft(2, "0")}/${d.year}';
  String describe(String q) {
    final m = queryScope(q);
    if (m == null) return q;
    return [
      if (m.start > 0) q.substring(0, m.start),
      if (m[1] != 'a') m[1] == 'v' ? 'Video' : 'Ảnh',
      if (m[2] != '00000000')
        '${dateLabel(DateTime.parse(m[2]!))} – ${dateLabel(DateTime.parse(m[3]!))}',
    ].join(' · ');
  }

  void remember() {
    final q = query.trim();
    if (q.isEmpty || hidden) return;
    setState(() {
      recent.remove(q);
      recent.insert(0, q);
      if (recent.length > 3) recent.removeLast();
    });
  }

  Future<void> pickRange() async {
    final dates = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1800),
      lastDate: DateTime(2200, 12, 31),
      initialDateRange: range,
      helpText: 'Chọn khoảng thời gian',
      saveText: 'Áp dụng',
      cancelText: 'Hủy',
      confirmText: 'Chọn',
    );
    if (mounted && !hidden && dates != null) setState(() => range = dates);
  }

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
      indexReady = false;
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
      final verified = <String>{};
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
              if (flags[tag] == true) verified.add(id);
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
      backed
        ..clear()
        ..addAll(verified);
      indexReady = true;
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
        final state = await visionStatus();
        if (state?['paused'] != false) {
          note = visionPauseReason(state);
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
                'Bộ lọc “${describe(query)}” sẽ được lưu và đồng bộ mã hóa khi bật sao lưu.',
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
      'filter': query,
      'deleted': remove,
      if (id != null && rules[id]?['exclude'] != null)
        'exclude': rules[id]!['exclude'],
    });
    if (!mounted) return;
    activeRule = '';
    search.clear();
    filter = '';
    range = null;
    media = 'a';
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
    final m = queryScope(q);
    media = m?[1] ?? 'a';
    range = m == null || m[2] == '00000000'
        ? null
        : DateTimeRange(
            start: DateTime.parse(m[2]!),
            end: DateTime.parse(m[3]!),
          );
    search.text = m == null ? q : q.substring(0, m.start);
    filter = search.text;
    activeRule = id;
  });
  @override
  Widget build(BuildContext context) {
    if (hidden) return const Scaffold(body: Center(child: Icon(Icons.lock)));
    if (dotFirst) {
      if (loading || !indexReady) {
        return Scaffold(
          appBar: AppBar(title: const Text('KCT Dot Mini')),
          body: Center(
            child: loading
                ? const CircularProgressIndicator()
                : TextButton(
                    onPressed: load,
                    child: const Text('Không đọc được chỉ mục · Thử lại'),
                  ),
          ),
        );
      }
      return DotPage(
        db,
        rows,
        tile,
        embedded: widget.embedded,
        onResult: (request) async {
          final source = db;
          if ((await currentStore()).key != source.key || !mounted || hidden) {
            return;
          }
          dotFirst = false;
          choose(request.query);
          if (request.skill == Skill.album) await saveRule();
        },
      );
    }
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
    final match = SearchService(query);
    final duplicates = match.duplicates
        ? duplicateIds({
            for (final p in rows)
              if (p.remote != null && p.type != "video") p.id: p.remote!.data,
          })
        : const <String>{};
    final hits = rows
        .where(
          (p) =>
              !excluded.contains(p.id) &&
              match.matches(
                p.index,
                duplicate: duplicates.contains(p.id),
                saved: p.remote != null || backed.contains(p.id),
                classified: p.labels.status == "AI_DONE",
              ),
        )
        .toList();
    final pending = rows.where((p) => p.labels.status != 'AI_DONE').length;
    return Scaffold(
      appBar: AppBar(
        title: const Brand(),
        centerTitle: false,
        titleSpacing: 0,
        actions: [
          IconButton(
            tooltip: 'KCT Dot Mini',
            icon: const Icon(Icons.blur_on, color: teal),
            onPressed: widget.embedded
                ? () => setState(() => dotFirst = true)
                : loading || running || !indexReady
                ? null
                : () async {
                    final source = db;
                    final request = await Navigator.push<Request>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => DotPage(source, rows, tile),
                      ),
                    );
                    if (request == null ||
                        !mounted ||
                        hidden ||
                        db.key != source.key) {
                      return;
                    }
                    if ((await currentStore()).key != source.key ||
                        !mounted ||
                        hidden) {
                      return;
                    }
                    choose(request.query);
                    if (request.skill == Skill.album) await saveRule();
                  },
          ),
          IconButton(
            tooltip: 'Công cụ AI',
            onPressed: () => setState(() => tools = !tools),
            icon: Icon(Icons.tune, color: tools ? teal : null),
          ),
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
                    Text(
                      albums
                          ? 'Album thông minh'
                          : widget.creating
                          ? 'Thêm album'
                          : 'Tìm ảnh',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 30,
                        letterSpacing: -.8,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (Platform.isIOS && albums && !loading)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.people_outline, color: teal),
                        title: const Text('Album Người'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: running
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => PeopleScreen(
                                    photos: List.of(rows),
                                    vault: db.key,
                                    thumbnail: thumb,
                                    open: open,
                                  ),
                                ),
                              ),
                      ),
                    if (loading) const LinearProgressIndicator(),
                    if (!loading && (tools || running))
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        initiallyExpanded: true,
                        title: Text(
                          'AI trên máy · ${rows.length - pending}/${rows.length}',
                        ),
                        subtitle: Text(
                          status == null
                              ? 'Không hỗ trợ Vision · Dùng nhãn thủ công'
                              : auto
                              ? 'Tự động'
                              : 'Thủ công',
                        ),
                        children: [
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
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => remember(),
                        autocorrect: false,
                        enableSuggestions: false,
                        maxLength: 120,
                        onChanged: (s) => setState(() => filter = s),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerLow,
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: Theme.of(
                                context,
                              ).colorScheme.outlineVariant,
                            ),
                          ),
                          counterText: '',
                          hintText: 'Tìm nhãn, tên tệp, năm…',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () => setState(() {
                              search.clear();
                              filter = '';
                            }),
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Loại nội dung',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (final option in [
                            ('a', 'Tất cả', Icons.collections_outlined),
                            ('p', 'Ảnh', Icons.image_outlined),
                            ('v', 'Video', Icons.videocam_outlined),
                          ])
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  right: option.$1 == 'v' ? 0 : 7,
                                ),
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    backgroundColor: media == option.$1
                                        ? teal
                                        : null,
                                    foregroundColor: media == option.$1
                                        ? Colors.white
                                        : Theme.of(
                                            context,
                                          ).colorScheme.onSurface,
                                    side: BorderSide(
                                      color: media == option.$1
                                          ? teal
                                          : Theme.of(
                                              context,
                                            ).colorScheme.outlineVariant,
                                    ),
                                  ),
                                  onPressed: () =>
                                      setState(() => media = option.$1),
                                  icon: Icon(option.$3, size: 18),
                                  label: Text(option.$2),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Khoảng thời gian',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Theme.of(
                            context,
                          ).colorScheme.onSurface,
                          padding: const EdgeInsets.only(left: 14, right: 5),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                          side: BorderSide(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        onPressed: pickRange,
                        child: Row(
                          children: [
                            const Icon(Icons.calendar_today_outlined, size: 18),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                range == null
                                    ? 'Tất cả thời gian'
                                    : '${dateLabel(range!.start)} – ${dateLabel(range!.end)}',
                              ),
                            ),
                            if (range != null)
                              IconButton(
                                tooltip: 'Xóa khoảng ngày',
                                onPressed: () => setState(() => range = null),
                                icon: const Icon(Icons.close, size: 18),
                              )
                            else
                              const Padding(
                                padding: EdgeInsets.all(10),
                                child: Icon(Icons.expand_more),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Divider(),
                      if (recent.isNotEmpty) ...[
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Tìm kiếm gần đây',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => setState(recent.clear),
                              child: const Text('Xóa tất cả'),
                            ),
                          ],
                        ),
                        for (final q in recent)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.search, size: 20),
                            title: Text(
                              describe(q),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => choose(q),
                            trailing: IconButton(
                              tooltip: 'Xóa tìm kiếm',
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () => setState(() => recent.remove(q)),
                            ),
                          ),
                        const Divider(),
                      ] else if (groups.keys.any((t) => t.startsWith('#')))
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final t
                                  in groups.keys
                                      .where((t) => t.startsWith('#'))
                                      .take(10))
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ActionChip(
                                    label: Text(t),
                                    onPressed: () {
                                      setState(() {
                                        search.text = t;
                                        filter = t;
                                      });
                                      remember();
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                      if (!loading && hits.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Text(
                            'Không có kết quả. Thử đổi từ khóa hoặc khoảng ngày.',
                          ),
                        ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Kết quả (${hits.length})',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 17,
                              ),
                            ),
                          ),
                          if (query.trim().isNotEmpty && !loading)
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
                            subtitle: Text(describe(r.value['filter'])),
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
                  childAspectRatio: albums ? 0.73 : 1,
                  mainAxisSpacing: albums ? 14 : 5,
                  crossAxisSpacing: albums ? 12 : 5,
                ),
                itemCount: albums ? groups.length : hits.length,
                itemBuilder: (_, i) {
                  if (albums) {
                    final e = groups.entries.elementAt(i);
                    return AlbumCard(
                      title: e.key == 'ảnh'
                          ? 'Ảnh'
                          : e.key == 'video'
                          ? 'Video'
                          : e.key.replaceFirst('#', ''),
                      count: Text('${e.value.length} mục'),
                      cover: tile(e.value.first),
                      icon: e.key == 'video'
                          ? Icons.videocam_outlined
                          : Icons.folder_outlined,
                      open: () => choose(
                        e.key == 'video' || e.key == 'ảnh'
                            ? scopedQuery(
                                '',
                                e.key == 'video' ? 'v' : 'p',
                                null,
                                null,
                              )
                            : e.key,
                      ),
                    );
                  }
                  final p = hits[i];
                  return InkWell(
                    onTap: () {
                      remember();
                      open(p);
                    },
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
