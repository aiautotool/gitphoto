import 'daybook.dart';
import 'discovery.dart';
import '../intelligence/assistant.dart';
import '../sync.dart' show libraryChanged;
import 'transfer.dart';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../gallery.dart' show Viewer;
import '../smart_screen.dart' show currentStore;
import '../vault_design.dart';
import '../vault_lock.dart';
import 'library.dart';
import 'engine.dart';
import 'reminders.dart';
import 'story.dart';

class MemoryShelf extends StatefulWidget {
  final VoidCallback backup;
  final bool visible;
  final bool asTab;
  final ValueChanged<MemoryLibrary>? onModel;
  const MemoryShelf({
    super.key,
    this.asTab = false,
    this.onModel,
    required this.backup,
    required this.visible,
  });
  @override
  State<MemoryShelf> createState() => MemoryShelfState();
}

class MemoryShelfState extends State<MemoryShelf> with WidgetsBindingObserver {
  MemoryLibrary? model;
  Timer? timer, midnight;
  void open() {
    final m = model;
    if (m != null && m.ready) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => MemoryHome(m, widget.backup)),
      );
    }
  }

  void changed() {
    if (!mounted) return;
    timer?.cancel();
    timer = Timer(const Duration(milliseconds: 500), () {
      if (mounted &&
          active &&
          !locked.value &&
          ModalRoute.of(context)?.isCurrent == true) {
        start();
      }
    });
  }

  void dayTimer() {
    midnight?.cancel();
    final now = DateTime.now();
    midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        if (mounted) {
          changed();
          dayTimer();
        }
      },
    );
  }

  String? error;
  bool active = true;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    locked.addListener(unlock);
    libraryChanged.addListener(changed);
    dayTimer();
    if (Platform.isIOS) {
      memoryChannel.setMethodCallHandler((call) async {
        if (call.method == 'renderProgress') {
          renderProgress.value = call.arguments as double;
        }
        if (call.method == 'tap') await tap();
      });
    }
    start();
  }

  void unlock() {
    if (!locked.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        changed();
        tap();
      });
    }
  }

  Future<void> tap() async {
    final m = model;
    if (!mounted ||
        m == null ||
        m.running ||
        !active ||
        locked.value ||
        !Platform.isIOS) {
      return;
    }
    final token = await memoryChannel.invokeMethod<String>('tap');
    if (!mounted || token == null || locked.value) return;
    final s = m.stories.where((e) => tokenForStory(m, e) == token).firstOrNull;
    if (s != null && mounted) await play(context, m, s, widget.backup);
  }

  Future<void> start() async {
    final g = ++generation;
    try {
      final db = await currentStore();
      if (!mounted || g != generation) return;
      if (model?.store.key == db.key && model!.ready) {
        if (error != null) setState(() => error = null);
        if (model!.enabled) await model!.scan();
      } else {
        if (model != null && Platform.isIOS) {
          await memoryChannel.invokeMethod("cancel");
        }
        if (!mounted || generation != g) return;
        model?.dispose();
        final m = MemoryLibrary(db);
        setState(() {
          model = m;
          error = null;
        });
        widget.onModel?.call(m);
        await m.init();
      }
      if (!mounted || g != generation) return;
      await tap();
      if (model!.enabled) await scheduleMemory(model!);
    } catch (_) {
      if (mounted && g == generation) {
        setState(() => error = 'Không mở được Kỷ niệm');
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      active = false;
      model?.epoch++;
      timer?.cancel();
    }
    if (state == AppLifecycleState.resumed) {
      active = true;
      timer?.cancel();
      timer = Timer(const Duration(seconds: 1), () {
        if (mounted &&
            !locked.value &&
            ModalRoute.of(context)?.isCurrent == true) {
          start();
        }
      });
    }
  }

  @override
  void dispose() {
    generation++;
    timer?.cancel();
    locked.removeListener(unlock);
    libraryChanged.removeListener(changed);
    midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (Platform.isIOS) memoryChannel.setMethodCallHandler(null);
    model?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) return const SizedBox.shrink();
    final m = model;
    if (error != null) {
      return TextButton(onPressed: start, child: Text('$error · Thử lại'));
    }
    if (widget.asTab) {
      if (m == null) {
        return const Center(child: CircularProgressIndicator.adaptive());
      }
      return ListenableBuilder(
        listenable: m,
        builder: (_, _) => m.ready
            ? MemoryHome(m, widget.backup, key: ObjectKey(m))
            : const Center(child: CircularProgressIndicator.adaptive()),
      );
    }
    if (m == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: m,
      builder: (_, _) => !m.showShelf
          ? const SizedBox.shrink()
          : Column(
              children: [
                SizedBox(
                  height: 40,
                  child: ListTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    leading: const Icon(
                      Icons.auto_awesome_outlined,
                      color: sea,
                    ),
                    title: const Text(
                      'Kỷ niệm',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: !m.ready
                        ? null
                        : () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MemoryHome(m, widget.backup),
                            ),
                          ),
                  ),
                ),
                if (m.enabled &&
                    m.stories.isNotEmpty &&
                    MediaQuery.sizeOf(context).height > 630)
                  SizedBox(
                    height: 108,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                      itemCount: m.stories.take(8).length,
                      separatorBuilder: (_, _) => const SizedBox(width: 9),
                      itemBuilder: (_, i) => SizedBox(
                        width: 162,
                        child: MemoryCard(m, m.stories[i], widget.backup),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class MemoryCard extends StatelessWidget {
  final MemoryLibrary m;
  final Story s;
  final VoidCallback backup;
  const MemoryCard(this.m, this.s, this.backup, {super.key});
  @override
  Widget build(BuildContext context) {
    final cover = s.ids.reduce(
      (a, b) => m.frames[a]!.score >= m.frames[b]!.score ? a : b,
    );
    return Semantics(
      button: true,
      label: '${s.title}, ${s.ids.length} mục',
      child: GestureDetector(
        onTap: () => play(context, m, s, backup),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            fit: StackFit.expand,
            children: [
              FutureBuilder<Uint8List?>(
                key: ValueKey(cover),
                future: m.image(cover),
                builder: (_, v) => v.data == null
                    ? const ColoredBox(
                        color: Color(0xff234854),
                        child: Icon(Icons.photo_outlined, color: Colors.white),
                      )
                    : Image.memory(v.data!, fit: BoxFit.cover),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black87],
                  ),
                ),
              ),
              Positioned(
                left: 12,
                bottom: 9,
                right: 8,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      '${s.ids.length} mục',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (!m.seen.contains(s.id))
                const Positioned(
                  top: 10,
                  right: 10,
                  child: Icon(Icons.circle, color: Colors.white, size: 9),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> play(
  BuildContext context,
  MemoryLibrary m,
  Story s,
  VoidCallback backup,
) async {
  if (!m.enabled || locked.value || m.closed) return;
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => StoryView(m, s.id, (id) async {
        final asset = m.assets[id];
        if (asset == null || !context.mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                Viewer(items: [asset], start: 0, showBackup: backup),
          ),
        );
      }),
    ),
  );
}

class MemoryHome extends StatefulWidget {
  final MemoryLibrary m;
  final VoidCallback backup;
  const MemoryHome(this.m, this.backup, {super.key});
  @override
  State<MemoryHome> createState() => _MemoryHomeState();
}

class _MemoryHomeState extends State<MemoryHome> {
  String filter = 'all';
  bool timeline = false;
  MemoryLibrary get m => widget.m;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: m,
    builder: (_, _) {
      final stories = m.stories
          .where(
            (s) => switch (filter) {
              'all' => true,
              'agent' => discoveries.contains(s.kind),
              'saved' => m.saved.containsKey(s.id),
              'liked' => m.likes.contains(s.id),
              _ => filter == s.kind,
            },
          )
          .toList();
      if (timeline) {
        stories.sort(
          (a, b) =>
              m.frames[b.ids.last]!.date.compareTo(m.frames[a.ids.last]!.date),
        );
      }
      return Scaffold(
        appBar: AppBar(
          title: const Text('Kỷ niệm'),
          actions: [
            if (m.enabled)
              IconButton(
                tooltip: 'Hỏi KCT Vault',
                icon: const Icon(Icons.manage_search),
                onPressed: m.running
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => Assistant(m, widget.backup),
                        ),
                      ),
              ),
            if (m.enabled)
              IconButton(
                tooltip: 'Làm mới',
                onPressed: m.running
                    ? null
                    : () async {
                        await m.scan();
                        await scheduleMemory(m);
                      },
                icon: const Icon(Icons.refresh),
              ),
            IconButton(
              tooltip: 'Tùy chọn',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => MemoryOptions(m)),
              ),
              icon: const Icon(Icons.tune),
            ),
          ],
        ),
        body: SafeArea(
          child: !m.enabled
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(26),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.auto_awesome, color: sea, size: 42),
                        const SizedBox(height: 16),
                        const Text(
                          'Tạo kỷ niệm trên máy',
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Dùng ảnh được cấp quyền, nhãn và nhóm Người đã xác nhận. Không gửi ảnh đến dịch vụ AI.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 18),
                        primary('Bật Kỷ niệm', Icons.auto_awesome, () async {
                          m.enabled = true;
                          await m.update();
                          await m.scan();
                          await scheduleMemory(m);
                        }),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    if (m.running) const LinearProgressIndicator(),
                    if (m.status.isNotEmpty) Text(m.status),
                    SizedBox(
                      height: 52,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        children: [
                          TextButton.icon(
                            onPressed: m.running
                                ? null
                                : () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => Daybook(m, widget.backup),
                                    ),
                                  ),
                            icon: const Icon(Icons.calendar_month_outlined),
                            label: const Text('Chọn ngày'),
                          ),
                          IconButton(
                            tooltip: 'Dòng thời gian',
                            onPressed: () =>
                                setState(() => timeline = !timeline),
                            icon: Icon(
                              timeline ? Icons.grid_view : Icons.timeline,
                            ),
                          ),
                          for (final item in {
                            'all': 'Tất cả',
                            if (m.stories.any(
                              (s) => discoveries.contains(s.kind),
                            ))
                              'agent':
                                  'Khám phá (${m.stories.where((s) => discoveries.contains(s.kind)).length})',
                            if (m.saved.isNotEmpty) 'saved': 'Đã lưu',
                            if (m.likes.isNotEmpty) 'liked': 'Yêu thích',
                            for (final s in m.stories) s.kind: kinds[s.kind]!,
                          }.entries)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                selected: filter == item.key,
                                label: Text(item.value),
                                onSelected: (_) =>
                                    setState(() => filter = item.key),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: stories.isEmpty
                          ? Center(
                              child: Text(
                                m.running
                                    ? 'Đang chọn ảnh…'
                                    : 'Chưa có kỷ niệm phù hợp',
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.all(16),
                              itemCount: stories.length,
                              itemBuilder: (_, i) {
                                final s = stories[i],
                                    start = m.frames[s.ids.first]!.date,
                                    end = m.frames[s.ids.last]!.date;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 18),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (timeline)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 8,
                                          ),
                                          child: Text(
                                            '${stamp(start)}${dateKey(start) == dateKey(end) ? "" : " – ${stamp(end)}"}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      SizedBox(
                                        height: timeline ? 145 : 206,
                                        child: MemoryCard(m, s, widget.backup),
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
    },
  );
}

class MemoryOptions extends StatelessWidget {
  final MemoryLibrary m;
  const MemoryOptions(this.m, {super.key});
  Future<void> change() async {
    await m.update();
    await scheduleMemory(m);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: m,
    builder: (_, _) => Scaffold(
      appBar: AppBar(title: const Text('Tùy chọn kỷ niệm')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GroupBox([
            SwitchListTile.adaptive(
              title: const Text('Kỷ niệm'),
              value: m.enabled,
              onChanged: (v) async {
                m.enabled = v;
                if (!v) {
                  m.epoch++;
                  m.notify = false;
                }
                await change();
                if (v) {
                  await m.scan();
                  await scheduleMemory(m);
                }
              },
            ),
            SwitchListTile.adaptive(
              title: const Text('Hiện trong Thư viện'),
              value: m.showShelf,
              onChanged: (v) {
                m.showShelf = v;
                change();
              },
            ),
            if (m.enabled)
              SwitchListTile.adaptive(
                title: const Text('Mở rộng ngày kỷ niệm ±1 ngày'),
                value: m.adjacent,
                onChanged: (v) {
                  m.adjacent = v;
                  change();
                },
              ),
          ]),
          if (m.enabled) ...[
            if (m.cache != null) SyncStories(m),
            if (Platform.isIOS)
              GroupBox([
                SwitchListTile.adaptive(
                  title: const Text('Nhắc kỷ niệm'),
                  subtitle: !m.notify
                      ? null
                      : Text(
                          m.nextReminder == null
                              ? 'Chưa có lịch nhắc'
                              : 'Tiếp theo · ${stamp(m.nextReminder!)} · ${m.nextReminder!.hour}h',
                        ),
                  value: m.notify,
                  onChanged: (v) async {
                    if (v &&
                        await memoryChannel.invokeMethod<bool>('permission') !=
                            true) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Chưa cấp quyền thông báo.'),
                          ),
                        );
                      }
                      return;
                    }
                    m.reminderChoice = v;
                    m.notify = v;
                    await change();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.notifications_active_outlined),
                  title: const Text('Gửi thông báo thử'),
                  onTap: () async {
                    final allowed =
                        await memoryChannel.invokeMethod<bool>('permission') ==
                        true;
                    final ok =
                        allowed &&
                        await memoryChannel.invokeMethod<bool>('test') == true;
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'Sẽ gửi sau 5 giây'
                                : allowed
                                ? 'Không gửi được thông báo'
                                : 'Bật thông báo cho KCT Vault trong Cài đặt iOS',
                          ),
                        ),
                      );
                    }
                  },
                ),
                if (m.notify)
                  ListTile(
                    title: const Text('Giờ nhắc'),
                    trailing: DropdownButton<int>(
                      value: m.hour,
                      items: [
                        for (int i = 9; i < 20; i++)
                          DropdownMenuItem(value: i, child: Text('$i:00')),
                      ],
                      onChanged: (v) {
                        m.hour = v!;
                        change();
                      },
                    ),
                  ),
              ]),
            GroupBox([
              ListTile(
                title: const Text('Thời lượng mỗi ảnh'),
                trailing: DropdownButton<int>(
                  value: m.seconds,
                  items: [
                    for (int i = 2; i <= 5; i++)
                      DropdownMenuItem(value: i, child: Text('$i giây')),
                  ],
                  onChanged: (v) {
                    m.seconds = v!;
                    change();
                  },
                ),
              ),
              entry(Icons.date_range, 'Ẩn khoảng ngày', () async {
                final d = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(1800),
                  lastDate: DateTime.now(),
                );
                if (d != null) {
                  m.ranges.add([dateKey(d.start), dateKey(d.end)]);
                  await change();
                }
              }),
              for (final range in m.ranges)
                ListTile(
                  title: Text(range.join(' – ')),
                  trailing: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      m.ranges.remove(range);
                      change();
                    },
                  ),
                ),
              ExpansionTile(
                title: const Text('Loại kỷ niệm'),
                children: [
                  for (final e in kinds.entries)
                    SwitchListTile.adaptive(
                      title: Text(e.value),
                      value: !m.hidden.contains('t:${e.key}'),
                      onChanged: (v) {
                        v
                            ? m.hidden.remove('t:${e.key}')
                            : m.hidden.add('t:${e.key}');
                        change();
                      },
                    ),
                ],
              ),
              if (m.names.isNotEmpty)
                ExpansionTile(
                  title: const Text('Ẩn người'),
                  children: [
                    for (final e in m.names.entries)
                      CheckboxListTile(
                        title: Text(e.value),
                        value: m.hidden.contains('p:${e.key}'),
                        onChanged: (v) {
                          v == true
                              ? m.hidden.add('p:${e.key}')
                              : m.hidden.remove('p:${e.key}');
                          change();
                        },
                      ),
                  ],
                ),
              SwitchListTile(
                title: const Text('Cá nhân hóa kỷ niệm'),
                value: m.learning.enabled,
                onChanged: (v) {
                  m.learning.enabled = v;
                  change();
                },
              ),
              entry(Icons.refresh, 'Đặt lại sở thích', () {
                m.learning.reset();
                change();
              }),
              if (m.hidden.isNotEmpty || m.ranges.isNotEmpty)
                entry(
                  Icons.visibility_outlined,
                  'Hiện lại nội dung đã ẩn',
                  () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text(
                          'Hiện lại tất cả nội dung đã ẩn trong Kỷ niệm?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c),
                            child: const Text('Hủy'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(c, true),
                            child: const Text('Hiện lại'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) {
                      m.hidden.clear();
                      m.ranges.clear();
                      await change();
                    }
                  },
                ),
            ]),
          ],
        ],
      ),
    ),
  );
}
