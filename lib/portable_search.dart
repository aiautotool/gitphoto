import 'security/key_ring.dart';
import 'app/search_service.dart';
import 'memories/portable.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'catalog.dart';
import 'github.dart';
import 'kcv.dart';
import 'tags.dart';

/// Session-only reader for the desktop/web manual connection form.
/// No disk cache of decrypted metadata. Typing never performs a network call.
class PortableSearch extends StatefulWidget {
  final String repo, token, secret;
  const PortableSearch({
    super.key,
    required this.repo,
    required this.token,
    required this.secret,
  });
  @override
  State<PortableSearch> createState() => _PortableSearchState();
}

class _PortableSearchState extends State<PortableSearch> {
  late String sessionKey = widget.secret;
  final client = http.Client();
  late final api = GitHub(widget.repo, widget.token, client);
  final search = TextEditingController();
  final localIndex = <String, String>{};
  final labels = <String, Labels>{};
  final media = <String, Map>{};
  final rules = <String, Map>{};
  bool busy = true;
  String note = 'Đang xác minh khóa và tải danh mục mã hóa…';
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    client.close();
    search.dispose();
    labels.clear();
    media.clear();
    rules.clear();
    super.dispose();
  }

  Future<void> load() async {
    try {
      if (sessionKey.length > 100) {
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        var value = '';
        final credential = await showDialog<(String, bool)>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Mở gói khóa V2'),
            content: TextField(
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (v) => value = v,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Hủy'),
              ),
              for (final recovery in [false, true])
                TextButton(
                  onPressed: () => Navigator.pop(ctx, (value, recovery)),
                  child: Text(recovery ? 'Mã khôi phục' : 'Mật khẩu'),
                ),
            ],
          ),
        );
        if (credential == null || !mounted) {
          note = 'Đã hủy mở kho.';
          return;
        }
        final (ring, master) = await KeyRing.restore(
          sessionKey,
          credential.$1,
          recovery: credential.$2,
        );
        sessionKey = await ring.runtimeKey(master);
      }
      if (!mounted) return;
      final tree = await api.tree();
      final root = await Kcv(
        rootId,
        sessionKey,
      ).open(await api.request(rootPath));
      if (utf8.decode(root) != 'KCT Vault 1/${api.identity}') {
        throw const FormatException();
      }
      final marker = fingerprint(sessionKey, 'keycheck/v2');
      final checkPath = api.path(marker);
      if (tree.containsKey(checkPath.substring('/contents/'.length))) {
        final check = await api.request(checkPath);
        if (check.length < 5 ||
            check[4] != 2 ||
            utf8.decode(await Kcv(marker, sessionKey).open(check)) != 'KCV2') {
          throw const FormatException();
        }
      }
      final events = <Map>[];
      for (final path in tree.keys) {
        if (!mounted) return;
        if (!path.startsWith('.kcv/records/')) continue;
        final id = path.split('/').last.split('.').first;
        if (recordPath(id) != '/contents/$path') continue;
        final blob = await api.request(recordPath(id));
        final plain = await Kcv(
          recordKey(sessionKey, id),
          sessionKey,
        ).open(blob);
        final m = jsonDecode(utf8.decode(plain));
        if (m['v'] == 1) events.add({...m as Map, 'event': id});
      }
      events.sort((a, b) {
        final t = (a['at'] as int).compareTo(b['at']);
        return t == 0 ? (a['event'] as String).compareTo(b['event']) : t;
      });
      for (final event in events) {
        final id = event['asset'];
        if (event['kind'] == 'rule') {
          rules[id] = event;
        } else {
          (labels[id] ??= Labels()).apply(event);
        }
      }
      rules.removeWhere((k, r) => r['deleted'] == true);
      for (final id in catalogIds(tree)) {
        if (!mounted) return;
        media[id] = await decodeManifest(
          sessionKey,
          id,
          await api.request(catalogPath(id)),
        );
      }
      note =
          'Đã mở ${media.length} mục · Tìm kiếm cục bộ. Trình phân loại ảnh chưa bật trên phiên bản này.';
    } catch (_) {
      media.clear();
      labels.clear();
      rules.clear();
      note =
          'Không mở được toàn bộ danh mục. Kiểm tra khóa, kho private và quyền đọc.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit(String id) async {
    String tag = '';
    final current = labels[id] ??= Labels();
    final change = await showDialog<(String, bool)>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nhãn ảnh'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                children: [
                  for (final t in current.tags)
                    InputChip(
                      label: Text('#$t'),
                      onDeleted: () => Navigator.pop(ctx, (t, false)),
                    ),
                ],
              ),
              TextField(
                maxLength: 80,
                autocorrect: false,
                enableSuggestions: false,
                onChanged: (v) => tag = canonical(v),
                decoration: const InputDecoration(hintText: 'Nhãn mới'),
              ),
              const Text(
                'Thêm hoặc xóa nhãn sẽ ghi một thay đổi mã hóa vào kho riêng.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
          FilledButton(
            onPressed: () {
              if (tag.isNotEmpty) Navigator.pop(ctx, (tag, true));
            },
            child: const Text('Thêm nhãn'),
          ),
        ],
      ),
    );
    if (change == null || !mounted) return;
    setState(() => busy = true);
    try {
      final event = {
        'v': 1,
        'at': DateTime.now().microsecondsSinceEpoch,
        'asset': id,
        'kind': 'edit',
        'tag': change.$1,
        'yes': change.$2,
      };
      final rid = newId();
      final codec = Kcv(recordKey(sessionKey, rid), sessionKey);
      final path = recordPath(rid);
      await api.check(true);
      final plain = utf8.decode(recordBytes(event));
      await api.request(
        path,
        sealed: await SealedUpload.create(codec, bytes(plain)),
      );
      if (utf8.decode(await codec.open(await api.request(path))) != plain) {
        throw const FormatException();
      }
      current.apply(event);
      localIndex.remove(id);
      note = 'Đã xác minh thay đổi mã hóa.';
    } catch (_) {
      note = 'Không xác minh được thay đổi. Mở lại danh mục để kiểm tra.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final match = SearchService(search.text);
    final duplicates = match.duplicates
        ? duplicateIds({
            for (final e in media.entries)
              if (e.value["type"] != "video") e.key: e.value,
          })
        : const <String>{};
    final hits =
        media.entries.where((e) {
          final m = e.value;
          return match.matches(
            localIndex.putIfAbsent(
              e.key,
              () => searchText(
                m['files'][0]['name'],
                m['type'],
                DateTime.parse(m['created']).toLocal(),
                labels[e.key]?.tags ?? [],
              ),
            ),
            duplicate: duplicates.contains(e.key),
            saved: true,
            classified: labels[e.key]?.status == 'AI_DONE',
          );
        }).toList()..sort(
          (a, b) =>
              (b.value['created'] as String).compareTo(a.value['created']),
        );
    final tags = labels.values.expand((l) => l.tags).toSet();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tìm trong Vault'),
        actions: [
          if (!busy && media.isNotEmpty)
            IconButton(
              tooltip: 'Kỷ niệm đã lưu',
              icon: const Icon(Icons.auto_awesome),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SavedReader(api, sessionKey, media),
                ),
              ),
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(note),
            if (busy) const LinearProgressIndicator(),
            const SizedBox(height: 12),
            TextField(
              controller: search,
              onChanged: (_) => setState(() {}),
              enableSuggestions: false,
              autocorrect: false,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Tên ảnh, nhãn, năm…',
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final r in rules.values)
                    ActionChip(
                      label: Text(r['title']),
                      onPressed: () =>
                          setState(() => search.text = r['filter']),
                    ),
                  for (final t in tags)
                    ActionChip(
                      label: Text('#$t'),
                      onPressed: () => setState(() => search.text = '#$t'),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: hits.length,
                itemBuilder: (_, i) {
                  final e = hits[i];
                  final m = e.value;
                  return ListTile(
                    leading: Icon(
                      m['type'] == 'video'
                          ? Icons.movie_outlined
                          : Icons.image_outlined,
                    ),
                    title: Text(m['files'][0]['name']),
                    subtitle: Text(
                      '${m['created'].split('T').first}  ${labels[e.key]?.tags.map((t) => '#$t').join(' ') ?? ''}',
                    ),
                    trailing: const Icon(Icons.sell_outlined),
                    onTap: busy ? null : () => edit(e.key),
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
