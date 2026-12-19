import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../gallery.dart' show Viewer;
import '../memories/library.dart';
import '../memories/engine.dart';
import '../vault_lock.dart';
import '../tags.dart';
import 'index.dart';

typedef _Request = ({
  List<FrameInfo> frames,
  MemoryRules rules,
  Map<String, Vector> vectors,
  Map<String, Map<String, bool>> edits,
  List<Sample> samples,
  List<Story> stories,
  String query,
  Map<String, String> names,
});
List<Hit> _search(_Request r) {
  final graph = PhotoGraph(
    r.frames,
    r.rules,
    r.vectors,
    r.edits,
    r.samples,
    r.stories,
  );
  return graph.ask(r.query, r.names, DateTime.now());
}

class Assistant extends StatefulWidget {
  final MemoryLibrary m;
  final VoidCallback backup;
  const Assistant(this.m, this.backup, {super.key});
  @override
  State<Assistant> createState() => _AssistantState();
}

class _AssistantState extends State<Assistant> {
  MemoryLibrary get m => widget.m;
  final input = TextEditingController();
  List<Hit> hits = [];
  List<Sample> samples = [];
  String? status;
  bool busy = true;
  int generation = 0;
  bool get valid =>
      mounted && !locked.value && !m.closed && m.enabled && !m.running;
  @override
  void initState() {
    super.initState();
    load();
    locked.addListener(close);
    m.addListener(close);
  }

  void close() {
    if (!valid && mounted) {
      generation++;
      final route = ModalRoute.of(context);
      if (route == null || !route.isActive) return;
      final navigator = Navigator.of(context);
      navigator.popUntil((r) => r == route || r.isFirst);
      if (route.isCurrent) navigator.pop();
    }
  }

  @override
  void dispose() {
    locked.removeListener(close);
    m.removeListener(close);
    input.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final record = await m.db.getRecord('adaptive/v1');
      if (!valid) return;
      samples = [
        for (final item in record?['samples'] ?? [])
          (
            id: item[0] as String,
            label: item[1] as String,
            yes: item[2] as bool,
          ),
      ];
      setState(() => busy = false);
    } catch (_) {
      if (mounted) setState(() => status = 'Không đọc được dữ liệu học');
    }
  }

  Future<void> save(List<Sample> next) async {
    if (!valid || busy) return;
    setState(() => busy = true);
    try {
      await m.db.save('adaptive/v1', {
        'version': version,
        'samples': [
          for (final s in next) [s.id, s.label, s.yes],
        ],
      });
      if (!valid) return;
      samples = next;
      await run();
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          status = 'Không lưu được phản hồi';
        });
      }
    }
  }

  Future<void> run() async {
    final token = ++generation;
    final q = input.text.trim();
    setState(() {
      busy = true;
      hits = [];
      status = null;
    });
    try {
      final result = q.isEmpty
          ? <Hit>[]
          : await compute(_search, (
              frames: m.frames.values.toList(),
              rules: m.rules,
              vectors: m.features,
              edits: m.edits,
              samples: samples,
              stories: m.stories,
              query: q,
              names: m.names,
            ));
      if (!valid || token != generation) return;
      setState(() {
        busy = false;
        hits = result;
        status = q.isEmpty
            ? null
            : result.isEmpty
            ? 'Chưa đủ bằng chứng'
            : '${result.length} ảnh phù hợp';
      });
    } catch (_) {
      if (mounted && token == generation) {
        setState(() {
          busy = false;
          status = 'Không tìm được ảnh. Thử lại';
        });
      }
    }
  }

  Future<void> teach(String id) async {
    String value = '';
    final decision = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Dạy khái niệm'),
        content: TextField(
          autofocus: true,
          maxLength: 48,
          decoration: const InputDecoration(hintText: 'Tên khái niệm'),
          onChanged: (v) => value = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Không thuộc'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Thuộc'),
          ),
        ],
      ),
    );
    if (!mounted || !valid || decision == null || canonical(value).isEmpty) {
      return;
    }
    final label = canonical(value);
    if (m.edits[id]?.containsKey(label) == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nhãn này đã được sửa trong thông tin ảnh'),
        ),
      );
      return;
    }
    input.text = value;
    await save([...samples, (id: id, label: label, yes: decision)]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Hỏi KCT Vault'),
      actions: [
        IconButton(
          tooltip: 'Hoàn tác lần dạy gần nhất',
          onPressed: busy || samples.isEmpty
              ? null
              : () => save(samples.sublist(0, samples.length - 1)),
          icon: const Icon(Icons.undo),
        ),
        IconButton(
          tooltip: 'Xóa kiến thức đã dạy',
          onPressed: busy || samples.isEmpty
              ? null
              : () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text(
                        'Xóa mọi phản hồi trong Hỏi KCT Vault?',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: const Text('Hủy'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('Xóa'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true) await save([]);
                },
          icon: const Icon(Icons.delete_outline),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: input,
              enabled: !busy,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => run(),
              decoration: InputDecoration(
                hintText: 'Ảnh biển năm ngoái',
                suffixIcon: IconButton(
                  onPressed: busy ? null : run,
                  icon: const Icon(Icons.search),
                ),
              ),
            ),
          ),
          if (busy) const LinearProgressIndicator(),
          if (status != null) Text(status!),
          Expanded(
            child: ListView.builder(
              itemCount: hits.length,
              itemBuilder: (c, i) {
                final h = hits[i], f = m.frames[h.id];
                if (f == null || !m.rules.allows(f)) {
                  return const SizedBox.shrink();
                }
                return ListTile(
                  leading: SizedBox.square(
                    dimension: 54,
                    child: FutureBuilder(
                      future: m.image(h.id),
                      builder: (_, snap) => snap.data == null
                          ? const Icon(Icons.image_outlined)
                          : Image.memory(snap.data!, fit: BoxFit.cover),
                    ),
                  ),
                  title: Text(stamp(f.date)),
                  subtitle: Text(h.evidence),
                  trailing: IconButton(
                    tooltip: 'Dạy khái niệm',
                    onPressed: busy ? null : () => teach(h.id),
                    icon: const Icon(Icons.school_outlined),
                  ),
                  onTap: () {
                    final asset = m.assets[h.id];
                    if (valid && asset != null && m.rules.allows(f)) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => Viewer(
                            items: [asset],
                            start: 0,
                            showBackup: widget.backup,
                          ),
                        ),
                      );
                    }
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
