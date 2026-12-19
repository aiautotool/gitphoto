import 'dart:io';
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'engine.dart';
import 'library.dart';
import 'reminders.dart';

class StoryView extends StatefulWidget {
  final MemoryLibrary m;
  final String start;
  final Future<void> Function(String) open;
  const StoryView(this.m, this.start, this.open, {super.key});
  @override
  State<StoryView> createState() => _StoryViewState();
}

class _StoryViewState extends State<StoryView>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  MemoryLibrary get m => widget.m;
  late final order = m.stories.map((s) => s.id).toList();
  late String current = widget.start;
  int pos = 0, epoch = 0;
  bool paused = false, hold = false, loading = true, background = false;
  Uint8List? bytes;
  late final clock = AnimationController(vsync: this)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) step(1);
    });
  Story? get story => m.stories.where((s) => s.id == current).firstOrNull;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    epoch++;
    WidgetsBinding.instance.removeObserver(this);
    cancelExport();
    clock.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      background = true;
      if (state == AppLifecycleState.paused) cancelExport();
      clock.stop();
    }
    if (state == AppLifecycleState.paused &&
        mounted &&
        ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
    if (state == AppLifecycleState.resumed) {
      background = false;
      resume();
    }
  }

  void resume() {
    if (!paused && !hold && !loading && !background && mounted) clock.forward();
  }

  Future<void> load() async {
    final generation = ++epoch;
    final s = story;
    if (s == null) return;
    pos = pos.clamp(0, s.ids.length - 1);
    clock.stop();
    clock.duration = Duration(seconds: m.seconds);
    clock.reset();
    setState(() {
      bytes = null;
      loading = true;
    });
    final raw = await m.image(s.ids[pos], large: true);
    if (!mounted || generation != epoch) return;
    setState(() {
      bytes = raw;
      loading = false;
    });
    if (raw != null && m.seen.add(s.id)) {
      unawaited(m.persist());
      unawaited(scheduleMemory(m));
    }
    resume();
  }

  void step(int delta) {
    final s = story;
    if (s == null) return;
    if (pos + delta >= s.ids.length) {
      Navigator.pop(context);
      return;
    }
    pos = (pos + delta).clamp(0, s.ids.length - 1);
    load();
  }

  void swipe(int delta) {
    final index = order.indexOf(current) + delta;
    if (index < 0 || index >= order.length) return;
    current = order[index];
    pos = 0;
    load();
  }

  bool rendering = false;
  Future<void> export(Story story) async {
    final format = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Xuất video MP4'),
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 22, vertical: 8),
            child: Text(
              'Video từ ảnh xem trước, không âm thanh. Tệp xuất ra ngoài Vault không được mã hóa.',
            ),
          ),
          for (final choice in ['9:16', '16:9', '1:1', '4:5'])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, choice),
              child: Text(choice),
            ),
        ],
      ),
    );
    if (format == null || !mounted || background) return;
    renderProgress.value = null;
    setState(() => rendering = true);
    String message = 'Đã hủy xuất video.';
    try {
      final images = <Uint8List>[];
      for (final id in story.ids) {
        if (!mounted || !rendering || background) return;
        final data = await m.image(id, large: true);
        if (data == null) throw const FormatException();
        images.add(data);
      }
      if (!mounted || !rendering || background) return;
      final saved = await memoryChannel.invokeMethod<bool>('render', {
        'images': images,
        'seconds': m.seconds,
        'format': format,
        'title': story.title,
        'dates': [for (final id in story.ids) stamp(m.frames[id]!.date)],
      });
      if (saved == true) message = 'Đã xuất MP4.';
    } catch (_) {
      message = 'Không thể xuất video. Kiểm tra ảnh và dung lượng trống.';
    } finally {
      if (mounted) {
        if (rendering) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(message)));
        }
        setState(() => rendering = false);
      }
    }
  }

  void cancelExport() {
    if (rendering) {
      rendering = false;
      unawaited(memoryChannel.invokeMethod('abort'));
    }
  }

  Future<void> action(String command) async {
    final s = story;
    if (s == null) return;
    final id = s.ids[pos], place = m.frames[id]?.place;
    clock.stop();
    hold = true;
    try {
      switch (command) {
        case 'original':
          await widget.open(id);
          return;
        case 'movie':
          await export(s);
          return;
        case 'like':
          final add = m.likes.add(current);
          if (!add) m.likes.remove(current);
          m.weights[s.kind] = ((m.weights[s.kind] ?? 0) + (add ? 1 : -1)).clamp(
            0,
            10,
          );
        case 'save':
          m.saved[current] = s.encode();
        case 'edit':
          final result = await Navigator.push<Story>(
            context,
            MaterialPageRoute(builder: (_) => EditStory(m, s)),
          );
          if (result == null || !mounted) return;
          m.saved[current] = result.encode();
          pos = 0;
        case 'hide':
          m.hidden.add('s:$current');
        case 'asset':
          m.hidden.add('a:$id');
        case 'place':
          if (place != null) m.hidden.add('l:$place');
        case 'remove':
          m.saved.remove(current);
          m.hidden.add('s:$current');
      }
      await m.update();
      await scheduleMemory(m);
      if (!mounted) return;
      if (story == null) {
        Navigator.pop(context);
        return;
      }
      await load();
    } finally {
      hold = false;
      resume();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = story;
    if (rendering) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ValueListenableBuilder<double?>(
                valueListenable: renderProgress,
                builder: (_, value, _) =>
                    CircularProgressIndicator(value: value),
              ),
              const Text('Đang tạo video…'),
              TextButton(
                onPressed: () {
                  cancelExport();
                  setState(() {});
                },
                child: const Text('Hủy'),
              ),
            ],
          ),
        ),
      );
    }
    if (s == null) return Scaffold(appBar: AppBar());
    final id = s.ids[pos];
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: IconTheme(
          data: const IconThemeData(color: Colors.white),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(9),
                child: AnimatedBuilder(
                  animation: clock,
                  builder: (_, _) => Row(
                    children: [
                      for (int i = 0; i < s.ids.length; i++)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 1),
                            child: LinearProgressIndicator(
                              minHeight: 3,
                              color: Colors.white,
                              backgroundColor: Colors.white24,
                              value: i < pos
                                  ? 1
                                  : i > pos
                                  ? 0
                                  : clock.value,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                  Expanded(
                    child: Text(
                      s.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    iconColor: Colors.white,
                    onOpened: () {
                      hold = true;
                      clock.stop();
                    },
                    onCanceled: () {
                      hold = false;
                      resume();
                    },
                    onSelected: action,
                    itemBuilder: (_) => [
                      for (final item in {
                        'edit': 'Chỉnh sửa',
                        if (Platform.isIOS) 'movie': 'Xuất video',
                        'asset': 'Ẩn ảnh này',
                        if (m.frames[id]?.place != null)
                          'place': 'Ẩn khu vực này',
                        'hide': 'Ẩn kỷ niệm',
                        if (m.saved.containsKey(current))
                          'remove': 'Xóa khỏi mục đã lưu',
                      }.entries)
                        PopupMenuItem(value: item.key, child: Text(item.value)),
                    ],
                  ),
                ],
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => step(
                    d.localPosition.dx < MediaQuery.sizeOf(context).width * .35
                        ? -1
                        : 1,
                  ),
                  onHorizontalDragEnd: (d) =>
                      swipe((d.primaryVelocity ?? 0) < 0 ? 1 : -1),
                  onLongPressStart: (_) {
                    hold = true;
                    clock.stop();
                  },
                  onLongPressEnd: (_) {
                    hold = false;
                    resume();
                  },
                  child: SizedBox.expand(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 400),
                      child: bytes != null
                          ? Image.memory(
                              bytes!,
                              key: ValueKey(id),
                              fit: BoxFit.contain,
                            )
                          : loading
                          ? const CircularProgressIndicator()
                          : const Center(
                              child: Text(
                                'Ảnh chưa có trên máy',
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
              Text(
                '${stamp(m.frames[id]!.date)}  ·  ${pos + 1}/${s.ids.length}',
                style: const TextStyle(color: Colors.white70),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    tooltip: 'Phát hoặc dừng',
                    onPressed: () {
                      setState(() => paused = !paused);
                      if (paused) {
                        clock.stop();
                      } else {
                        resume();
                      }
                    },
                    icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                  ),
                  IconButton(
                    tooltip: 'Yêu thích',
                    onPressed: () => action('like'),
                    icon: Icon(
                      m.likes.contains(current)
                          ? Icons.favorite
                          : Icons.favorite_outline,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Xem bản gốc',
                    onPressed: () => action('original'),
                    icon: const Icon(Icons.open_in_full),
                  ),
                  IconButton(
                    tooltip: 'Lưu kỷ niệm',
                    onPressed: () => action('save'),
                    icon: Icon(
                      m.saved.containsKey(current)
                          ? Icons.bookmark
                          : Icons.bookmark_border,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class EditStory extends StatefulWidget {
  final MemoryLibrary m;
  final Story story;
  const EditStory(this.m, this.story, {super.key});
  @override
  State<EditStory> createState() => _EditStoryState();
}

class _EditStoryState extends State<EditStory> {
  late final title = TextEditingController(text: widget.story.title);
  late final ids = List.of(widget.story.ids);
  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Chỉnh sửa'),
      actions: [
        TextButton(
          onPressed: () {
            if (title.text.trim().isNotEmpty) {
              Navigator.pop(
                context,
                Story(
                  widget.story.id,
                  widget.story.kind,
                  title.text.trim(),
                  ids,
                ),
              );
            }
          },
          child: const Text('Lưu'),
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: title,
            maxLength: 80,
            autocorrect: false,
            enableSuggestions: false,
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            itemCount: ids.length,
            onReorderItem: (a, b) => setState(() {
              final id = ids.removeAt(a);
              ids.insert(b, id);
            }),
            itemBuilder: (_, i) => ListTile(
              key: ValueKey(ids[i]),
              leading: SizedBox.square(
                dimension: 50,
                child: FutureBuilder(
                  future: widget.m.image(ids[i]),
                  builder: (_, v) => v.data == null
                      ? const Icon(Icons.image)
                      : Image.memory(v.data!, fit: BoxFit.cover),
                ),
              ),
              title: Text(stamp(widget.m.frames[ids[i]]!.date)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: ids.length < 2
                        ? null
                        : () => setState(() => ids.removeAt(i)),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  ReorderableDragStartListener(
                    index: i,
                    child: const Icon(Icons.drag_handle),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
