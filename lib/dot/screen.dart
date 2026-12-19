import '../app/search_service.dart';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import '../smart_screen.dart' show SmartPhoto, currentStore;
import '../smart_store.dart';
import '../tags.dart';
import '../sync.dart';
import '../vault_lock.dart';
import 'profile.dart';
import 'intent.dart';

class DotPage extends StatefulWidget {
  final bool embedded;
  final SmartStore db;
  final List<SmartPhoto> rows;
  final Widget Function(SmartPhoto) tile;
  final Future<void> Function(Request)? onResult;
  const DotPage(
    this.db,
    this.rows,
    this.tile, {
    super.key,
    this.onResult,
    this.embedded = false,
  });
  @override
  State<DotPage> createState() => _DotPageState();
}

class _DotPageState extends State<DotPage> with WidgetsBindingObserver {
  final input = TextEditingController();
  final messages = <String>[];
  final preview = <SmartPhoto>[];
  Request? prior;
  DotProfile? profile;
  int tab = 0;
  bool busy = true, closed = false;
  String? suggestion;
  bool get active => mounted && !closed && !locked.value;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    locked.addListener(check);
    load();
  }

  void check() {
    if (locked.value) close();
  }

  void close() {
    if (!mounted || closed) return;
    closed = true;
    final route = ModalRoute.of(context);
    if (!widget.embedded && route != null && route.isActive) {
      Navigator.of(context).popUntil((r) => r == route || r.isFirst);
      if (route.isCurrent) Navigator.pop(context);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) close();
  }

  @override
  void dispose() {
    locked.removeListener(check);
    WidgetsBinding.instance.removeObserver(this);
    input.dispose();
    super.dispose();
  }

  Future<bool> guard() async {
    if (!active) return false;
    final db = await currentStore();
    if (!active || db.key != widget.db.key) {
      close();
      return false;
    }
    if (widget.rows.any((p) => p.local != null) &&
        !(await PhotoManager.getPermissionState(
          requestOption: const PermissionRequestOption(),
        )).hasAccess) {
      close();
      return false;
    }
    return active;
  }

  String digest() {
    final now = DateTime.now(), rows = widget.rows;
    final n = rows.where((p) => dayCode(p.date) == dayCode(now)).length;
    final pending = rows.where((p) => p.labels.status != 'AI_DONE').length;
    return '$n mục chụp hôm nay · $pending mục chưa phân loại xong trong chỉ mục.';
  }

  void suggest() {
    final p = profile!;
    final counts = <String, int>{};
    for (final row in widget.rows) {
      for (final tag in row.labels.tags) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    final topics = counts.keys
        .where((t) => counts[t]! >= 3 && (p.weights[t] ?? 0) >= 0)
        .toList();
    int score(String t) => counts[t]! + (p.weights[t] ?? 0) * 10;
    topics.sort((a, b) => score(b).compareTo(score(a)));
    suggestion = topics.firstOrNull;
  }

  Future<void> load() async {
    try {
      if (!await guard()) return;
      final p = await DotProfile.load(widget.db);
      if (!active) return;
      profile = p;
      if (!p.paused) {
        messages.add(digest());
        suggest();
        if (p.due(DateTime.now())) {
          p.last = dayCode(DateTime.now());
          messages.add('Đến lịch xem lại ảnh Chủ nhật.');
          p.log.insert(0, '${p.last} · Nhắc xem ảnh');
          await p.save(widget.db);
        }
      }
    } catch (_) {
      profile = null;
      messages.add('Không đọc được trí nhớ Dot.');
    }
    if (active) setState(() => busy = false);
  }

  Future<void> showResults(Request result) async {
    if (!active) return;
    if (widget.onResult != null) {
      await widget.onResult!(result);
    } else {
      Navigator.pop(context, result);
    }
  }

  Future<void> send(String text) async {
    final p = profile;
    if (!active || busy || p == null || p.paused || text.trim().isEmpty) return;
    setState(() {
      busy = true;
      input.clear();
      messages.add('Bạn · $text');
      preview.clear();
    });
    try {
      if (!await guard()) return;
      final r = parseDot(text, DateTime.now(), prior);
      final rows = widget.rows;
      switch (r.skill) {
        case Skill.search:
        case Skill.count:
        case Skill.recall:
        case Skill.album:
          final matches = SearchService(r.query).text;
          int n = 0;
          for (int i = 0; i < rows.length; i++) {
            if (i % 500 == 0) {
              await Future<void>.delayed(Duration.zero);
              if (!active) return;
            }
            if (matches(rows[i].index)) {
              n++;
              if (preview.length < 6) preview.add(rows[i]);
            }
          }
          prior = r;
          messages.add('$n mục phù hợp trong chỉ mục.');
          if (r.skill == Skill.album && n > 0 && mounted && active) {
            await showResults(r);
            return;
          }
        case Skill.backup:
          final flags = await prefs.getAll();
          final local = rows.where((p) => p.local != null);
          final verified = local
              .where((p) => flags[assetTag(widget.db.key, p.local!)] == true)
              .length;
          messages.add(
            local.isEmpty
                ? 'Không có mục trên máy để kiểm tra.'
                : '$verified/${local.length} mục trên máy có dấu sao lưu cục bộ. Chưa kiểm tra lại GitHub.',
          );
        case Skill.digest:
          messages.add(digest());
        case Skill.remember:
          p.vote(r.tag, 1);
          suggest();
          messages.add('Đã ghi nhớ sở thích trên máy.');
        case Skill.memory:
          tab = 2;
        case Skill.schedule:
          p.sunday = true;
          messages.add('Dot sẽ nhắc khi bạn mở Dot vào Chủ nhật.');
        case Skill.blocked:
          messages.add(
            'Hãy dùng chức năng bảo mật hoặc sao lưu của Vault cho thao tác này.',
          );
        case Skill.unknown:
          messages.add('Mình chưa hiểu. Thử “Tìm ảnh biển năm ngoái”.');
      }
      if (!active) return;
      p.log.insert(0, '${dayCode(DateTime.now())} · ${r.skill.name}');
      await p.save(widget.db);
    } catch (_) {
      messages.add('Không hoàn tất được yêu cầu.');
    } finally {
      if (active) setState(() => busy = false);
    }
  }

  Future<void> change(VoidCallback fn) async {
    if (busy || profile == null) return;
    setState(() => busy = true);
    try {
      if (!await guard()) return;
      fn();
      await profile!.save(widget.db);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không lưu được tùy chọn')),
        );
      }
    } finally {
      if (active) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = profile;
    return Scaffold(
      appBar: AppBar(
        title: Text(['Dot', 'Hoạt động', 'Trí nhớ', 'Cài đặt Dot'][tab]),
        leading: widget.embedded && tab != 0
            ? BackButton(onPressed: () => setState(() => tab = 0))
            : null,
        actions: [
          if (widget.embedded)
            PopupMenuButton<int>(
              tooltip: 'Tùy chọn Dot',
              onSelected: (i) => setState(() => tab = i),
              itemBuilder: (_) => [
                for (int i = 0; i < 4; i++)
                  PopupMenuItem(
                    value: i,
                    child: Text(
                      ['Trò chuyện', 'Hoạt động', 'Trí nhớ', 'Cài đặt Dot'][i],
                    ),
                  ),
              ],
            ),
        ],
      ),
      bottomNavigationBar: widget.embedded
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) => setState(() => tab = i),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.blur_on), label: 'Dot'),
                NavigationDestination(
                  icon: Icon(Icons.history),
                  label: 'Hoạt động',
                ),
                NavigationDestination(
                  icon: Icon(Icons.psychology_outlined),
                  label: 'Trí nhớ',
                ),
                NavigationDestination(icon: Icon(Icons.tune), label: 'Cài đặt'),
              ],
            ),
      body: SafeArea(
        child: Column(
          children: [
            if (busy) const LinearProgressIndicator(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (p == null)
                    ...messages.map(Text.new)
                  else if (tab == 3) ...[
                    SwitchListTile(
                      title: const Text('Bật Dot'),
                      value: !p.paused,
                      onChanged: (v) => change(() {
                        p.paused = !v;
                        if (!v) {
                          messages.clear();
                          preview.clear();
                          prior = null;
                          suggestion = null;
                        } else {
                          suggest();
                        }
                      }),
                    ),
                    SwitchListTile(
                      title: const Text('Nhắc khi mở Dot vào Chủ nhật'),
                      value: p.sunday,
                      onChanged: p.paused
                          ? null
                          : (v) => change(() => p.sunday = v),
                    ),
                  ] else if (tab == 2) ...[
                    if (p.weights.isEmpty)
                      const Text('Chưa có sở thích đã lưu'),
                    for (final e in p.weights.entries)
                      ListTile(
                        title: Text(e.key),
                        trailing: Text('${e.value}'),
                      ),
                    TextButton(
                      onPressed: () async {
                        final yes = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: const Text(
                              'Xóa sở thích, lịch và nhật ký Dot?',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(c, false),
                                child: const Text('Hủy'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(c, true),
                                child: const Text('Xóa'),
                              ),
                            ],
                          ),
                        );
                        if (yes == true && active) {
                          await change(() {
                            p.clear();
                            messages.clear();
                            preview.clear();
                            prior = null;
                            suggestion = null;
                            input.clear();
                          });
                        }
                      },
                      child: const Text('Xóa trí nhớ Dot'),
                    ),
                  ] else if (tab == 1) ...[
                    if (p.log.isEmpty) const Text('Chưa có hoạt động'),
                    for (final line in p.log.take(40))
                      ListTile(title: Text(line)),
                  ] else if (p.paused)
                    const Text('Dot đang tạm dừng')
                  else ...[
                    Center(
                      child: Container(
                        width: 76,
                        height: 76,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            center: Alignment(-.35, -.45),
                            radius: 1,
                            colors: [
                              Color(0xffbbfff7),
                              Color(0xff00b6ac),
                              Color(0xff003c66),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Chào bạn, tôi là Dot.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const Center(child: Text('AI trên thiết bị')),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final q in availableShortcuts(DateTime.now()))
                          ActionChip(label: Text(q), onPressed: () => send(q)),
                      ],
                    ),
                    if (suggestion != null)
                      ListTile(
                        title: Text('Xem #$suggestion'),
                        onTap: () => send('Tìm ảnh $suggestion'),
                        trailing: IconButton(
                          tooltip: 'Bớt gợi ý này',
                          icon: const Icon(Icons.thumb_down_outlined),
                          onPressed: () => change(() {
                            p.vote(suggestion!, -1);
                            suggest();
                          }),
                        ),
                      ),
                    for (final line in messages.skip(
                      messages.length > 8 ? messages.length - 8 : 0,
                    ))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(line),
                      ),
                    if (preview.isNotEmpty) ...[
                      GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: 3,
                        crossAxisSpacing: 4,
                        mainAxisSpacing: 4,
                        children: preview.map(widget.tile).toList(),
                      ),
                      TextButton(
                        onPressed: busy ? null : () => showResults(prior!),
                        child: const Text('Xem kết quả'),
                      ),
                    ],
                  ],
                ],
              ),
            ),
            if (tab == 0 && p != null && !p.paused)
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  controller: input,
                  enabled: !busy,
                  maxLength: 200,
                  textInputAction: TextInputAction.send,
                  onSubmitted: send,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: 'Hỏi Dot…',
                    suffixIcon: IconButton(
                      onPressed: () => send(input.text),
                      icon: const Icon(Icons.send),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
