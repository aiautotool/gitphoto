import 'package:flutter/material.dart';
import '../gallery.dart' show Viewer;
import '../vault_lock.dart';
import 'library.dart';
import 'engine.dart';

class Daybook extends StatefulWidget {
  final MemoryLibrary m;
  final VoidCallback backup;
  const Daybook(this.m, this.backup, {super.key});
  @override
  State<Daybook> createState() => _DaybookState();
}

class _DaybookState extends State<Daybook> {
  MemoryLibrary get m => widget.m;
  final days = <String, List<FrameInfo>>{};
  late final List<String> dates;
  late String selected;
  final notes = <String, String>{};
  bool ready = false;
  bool get valid =>
      mounted && !locked.value && m.enabled && !m.closed && !m.running;
  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    for (final f in m.frames.values) {
      if (m.rules.allows(f) &&
          !f.date.isAfter(now) &&
          f.date.millisecondsSinceEpoch != 0) {
        (days[dateKey(f.date)] ??= []).add(f);
      }
    }
    dates = days.keys.toList()..sort();
    selected = dates.lastOrNull ?? dateKey(now);
    load();
  }

  Future<void> load() async {
    try {
      final record = await m.db.getRecord('daybook/v1');
      if (!valid) return;
      setState(() {
        notes.addAll(Map<String, String>.from(record ?? {}));
        ready = true;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Không đọc được lời kể')));
      }
    }
  }

  Future<void> edit(FrameInfo f) async {
    if (!valid || !ready || !m.rules.allows(f)) return;
    var value = notes[f.id] ?? '';
    final result = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Lời kể trên máy'),
        content: TextFormField(
          initialValue: value,
          minLines: 3,
          maxLines: 6,
          maxLength: 2000,
          autofocus: true,
          onChanged: (s) => value = s,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, value.trim()),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    if (result == null || !valid || !m.rules.allows(f)) return;
    final next = {...notes};
    if (result.isEmpty) {
      next.remove(f.id);
    } else {
      next[f.id] = result;
    }
    setState(() => ready = false);
    try {
      await m.db.save('daybook/v1', next);
      if (mounted) {
        setState(() {
          notes
            ..clear()
            ..addAll(next);
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Không lưu được lời kể')));
      }
    } finally {
      if (mounted) setState(() => ready = true);
    }
  }

  Future<void> pick() async {
    final first = dates.isEmpty ? DateTime(1900) : DateTime.parse(dates.first);
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(selected),
      firstDate: first.year < 1900 ? first : DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (date != null && valid) setState(() => selected = dateKey(date));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([m, locked]),
    builder: (_, child) {
      if (!valid) return const Scaffold();
      final photos = (days[selected] ?? []).where(m.rules.allows).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      final before = dates.where((d) => d.compareTo(selected) < 0).lastOrNull,
          after = dates.where((d) => d.compareTo(selected) > 0).firstOrNull;
      final places = photos
          .map((f) => f.place)
          .whereType<String>()
          .toSet()
          .toList();
      final names = photos
          .expand((f) => f.people)
          .map((id) => m.names[id])
          .whereType<String>()
          .toSet();
      return Scaffold(
        appBar: AppBar(title: const Text('Cỗ máy thời gian')),
        body: SafeArea(
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    tooltip: 'Ngày trước có ảnh',
                    onPressed: before == null
                        ? null
                        : () => setState(() => selected = before),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  TextButton.icon(
                    onPressed: pick,
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: Text(stamp(DateTime.parse(selected))),
                  ),
                  IconButton(
                    tooltip: 'Ngày sau có ảnh',
                    onPressed: after == null
                        ? null
                        : () => setState(() => selected = after),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              if (photos.isEmpty)
                const Expanded(
                  child: Center(child: Text('Không có ảnh trong ngày này')),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    [
                      '${photos.length} mục',
                      if (places.isNotEmpty) '${places.length} khu vực',
                      ...names,
                    ].join(' · '),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    key: ValueKey(selected),
                    itemCount: photos.length,
                    itemBuilder: (_, i) {
                      final f = photos[i];
                      final time = f.date.toIso8601String().substring(11, 16);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (i == 0 ||
                              f.date.difference(photos[i - 1].date).inHours >=
                                  4)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                              child: Text(
                                time,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            leading: SizedBox.square(
                              dimension: 56,
                              child: FutureBuilder(
                                key: ValueKey(f.id),
                                future: m.image(f.id),
                                builder: (_, snap) => snap.data == null
                                    ? const Icon(Icons.image_outlined)
                                    : ClipRRect(
                                        borderRadius: BorderRadius.circular(9),
                                        child: Image.memory(
                                          snap.data!,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                              ),
                            ),
                            title: Text(
                              [
                                time,
                                if (f.place != null)
                                  'Khu vực ${places.indexOf(f.place!) + 1}',
                                ...f.tags
                                    .take(2)
                                    .map((t) => t.replaceAll('_', ' ')),
                              ].join(' · '),
                            ),
                            subtitle: notes[f.id] == null
                                ? null
                                : Text(notes[f.id]!),
                            trailing: IconButton(
                              tooltip: 'Lời kể',
                              onPressed: ready ? () => edit(f) : null,
                              icon: Icon(
                                notes.containsKey(f.id)
                                    ? Icons.edit_note
                                    : Icons.note_add_outlined,
                              ),
                            ),
                            onTap: () {
                              final asset = m.assets[f.id];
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
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
