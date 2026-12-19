import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../catalog.dart';
import '../github.dart';
import '../kcv.dart';
import 'envelope.dart';
import 'engine.dart';

class SavedReader extends StatefulWidget {
  final GitHub api;
  final String secret;
  final Map<String, Map> catalog;
  const SavedReader(this.api, this.secret, this.catalog, {super.key});
  @override
  State<SavedReader> createState() => _SavedReaderState();
}

class _SavedReaderState extends State<SavedReader> {
  final stories = <Story>[];
  String? note = 'Đang xác minh…';
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final tree = await widget.api.tree();
      final blocked = <String>{}, types = <String>{};
      final dates = <List<String>>[];
      final records = <String, Map>{};
      for (final path in tree.keys.where(
        (p) => p.startsWith('.kcv/memories/'),
      )) {
        if (!mounted) return;
        final id = path.split('/').last.split('.').first;
        parseId(id);
        if (memoryPath(id) != '/contents/$path') throw const FormatException();
        final value = await decodeRevision(
          widget.secret,
          id,
          tree[path]!,
          await widget.api.request(memoryPath(id)),
        );
        if (value['block'] != null) {
          blocked.addAll(List<String>.from(value['block']));
          types.addAll(List<String>.from(value['types']));
          for (final range in value['ranges']) {
            dates.add(List<String>.from(range));
          }
        } else {
          records[id] = value;
        }
      }
      for (final e in records.entries) {
        final m = e.value;
        if (types.contains('saved') ||
            types.contains(m['kind']) ||
            !kinds.containsKey(m['kind'])) {
          continue;
        }
        final ids = List<String>.from(m['ids']).where((id) {
          final meta = widget.catalog[id];
          if (meta == null || blocked.contains(id)) return false;
          final day = dateKey(DateTime.parse(meta['created']).toLocal());
          return !dates.any(
            (r) => day.compareTo(r.first) >= 0 && day.compareTo(r.last) <= 0,
          );
        }).toList();
        if (ids.isNotEmpty) {
          stories.add(Story(e.key, m['kind'], m['title'], ids));
        }
      }
      note = stories.isEmpty ? 'Chưa có kỷ niệm đã đồng bộ.' : null;
    } catch (_) {
      stories.clear();
      note = 'Không thể xác minh kỷ niệm.';
    }
    if (mounted) setState(() {});
  }

  Future<Uint8List> preview(String id) async {
    parseId(id);
    return Kcv(
      fingerprint(widget.secret, 'preview/$id'),
      widget.secret,
    ).open(await widget.api.request(previewPath(id)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Kỷ niệm đã lưu')),
    body: note != null
        ? Center(child: Text(note!))
        : ListView.builder(
            itemCount: stories.length,
            itemBuilder: (_, i) {
              final s = stories[i];
              return ListTile(
                leading: const Icon(Icons.auto_awesome),
                title: Text(s.title),
                subtitle: Text('${s.ids.length} mục'),
                trailing: const Icon(Icons.play_circle_outline),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => _Playback(s, preview)),
                ),
              );
            },
          ),
  );
}

class _Playback extends StatefulWidget {
  final Story story;
  final Future<Uint8List> Function(String) load;
  const _Playback(this.story, this.load);
  @override
  State<_Playback> createState() => _PlaybackState();
}

class _PlaybackState extends State<_Playback> {
  Timer? timer;
  int index = 0, generation = 0;
  bool pause = false, failed = false;
  Uint8List? data;
  @override
  void initState() {
    super.initState();
    show(0);
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void arm() {
    timer?.cancel();
    if (!pause &&
        !failed &&
        data != null &&
        index + 1 < widget.story.ids.length) {
      timer = Timer(const Duration(seconds: 4), () => show(index + 1));
    }
  }

  Future<void> show(int i) async {
    timer?.cancel();
    final g = ++generation;
    setState(() {
      index = i;
      data = null;
      failed = false;
    });
    try {
      final image = await widget.load(widget.story.ids[i]);
      if (!mounted || g != generation) return;
      setState(() => data = image);
      arm();
    } catch (_) {
      if (mounted && g == generation) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.story.title)),
    body: Column(
      children: [
        Expanded(
          child: Center(
            child: failed
                ? TextButton(
                    onPressed: () => show(index),
                    child: const Text('Không tải được ảnh · Thử lại'),
                  )
                : data == null
                ? const CircularProgressIndicator()
                : Image.memory(data!, fit: BoxFit.contain),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              onPressed: index == 0 ? null : () => show(index - 1),
              icon: const Icon(Icons.chevron_left),
            ),
            Text('${index + 1} / ${widget.story.ids.length}'),
            IconButton(
              onPressed: () {
                setState(() => pause = !pause);
                arm();
              },
              icon: Icon(pause ? Icons.play_arrow : Icons.pause),
            ),
            IconButton(
              onPressed: index + 1 == widget.story.ids.length
                  ? null
                  : () => show(index + 1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ],
    ),
  );
}
