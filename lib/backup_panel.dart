import 'security/center.dart';
import 'design_system/vault_theme.dart';
import 'vault_settings.dart';
import 'vault_design.dart';
import 'vault_storage.dart';
import 'queue_view.dart';
import 'smart_jobs.dart';
import 'takeout.dart';
import 'takeout_screen.dart';
import 'key_screen.dart';
import 'free_space.dart';
import 'dart:io';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:workmanager/workmanager.dart';
import 'account.dart';
import 'backup.dart';
import 'github.dart';
import 'kcv.dart';
import 'sync.dart';

class BackupPanel extends StatefulWidget {
  final VoidCallback onSetup, showBackup;
  final bool visible;
  const BackupPanel({
    super.key,
    required this.onSetup,
    required this.visible,
    required this.showBackup,
  });
  @override
  State<BackupPanel> createState() => _BackupPanelState();
}

class _BackupPanelState extends State<BackupPanel> with WidgetsBindingObserver {
  final client = http.Client();
  late final api = AccountApi(client);
  final name = TextEditingController(text: 'kct-vault');
  String? user, repo, code;
  String status = '', warning = '';
  bool busy = false, working = false, enabled = false;
  List<String> repos = [];
  Timer? timer;
  int attempt = 0;
  String stage = 'Đọc phiên đã lưu';
  bool connected = false, power = false;
  String bgInfo = '';
  Future<void> readBackground() async {
    if (!enabled || !Platform.isIOS) return;
    try {
      final state = await backgroundChannel.invokeMapMethod<String, bool>(
        'status',
      );
      final reason = await blockedReason(background: true);
      final last = await prefs.getString('lastBackground');
      bgInfo = [
        if (state?['enabled'] != true)
          'iOS đang hạn chế chạy nền. Kiểm tra Làm mới ứng dụng trong nền và Chế độ nguồn điện thấp.'
        else if (state?['pending'] != true)
          'Chưa có lịch xử lý dài. Nhấn để đặt lại.'
        else
          'Đã đặt lịch với iOS',
        ?reason,
        if (last != null) 'Lần chạy nền · $last',
      ].join('\n');
    } catch (_) {
      bgInfo = 'Không đọc được lịch nền.';
    }
    refresh();
  }

  void step(String s) {
    stage = s;
    status = '$s…';
    refresh();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    run(() async {
      wifiOnly.value = await prefs.getBool('bgWifi') ?? true;
      power = await prefs.getBool('bgPower') ?? false;
      user = await store.read(key: 'login');
      final config = await store.read(key: 'auto');
      enabled = config != null;
      if (enabled) {
        repo = jsonDecode(config!)['repo'];
        if (Platform.isIOS) {
          try {
            await schedule();
            await readBackground();
          } catch (_) {
            warning = 'Chưa đặt được lịch nền.';
          }
        }
        unawaited(sync());
      } else if (await store.read(key: 'oauth') != null) {
        if (await prefs.getBool('openedSetup031') != true && mounted) {
          widget.onSetup();
          await prefs.setBool('openedSetup031', true);
        }
        await profile();
      } else {
        final pending = await store.read(key: 'pending');
        if (pending != null) {
          final device = jsonDecode(pending);
          if (device['deadline'] > DateTime.now().millisecondsSinceEpoch) {
            await finish(device, ++attempt);
          } else {
            await store.delete(key: 'pending');
          }
        }
      }
    });
    timer = Timer.periodic(const Duration(minutes: 2), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        sync();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      readBackground();
      sync();
    }
    if (state == AppLifecycleState.paused && enabled && Platform.isIOS) {
      unawaited(queueProcessing().catchError((_) => false));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    attempt++;
    timer?.cancel();
    name.dispose();
    client.close();
    super.dispose();
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  Future<void> run(Future<void> Function() job) async {
    if (busy) return;
    busy = true;
    status = '';
    refresh();
    try {
      await job();
    } on GitFailure catch (e) {
      status = '$stage · ${e.message}';
      if (e.status == 401) {
        connected = false;
      }
    } on PlatformException {
      status =
          '$stage · iOS không thực hiện được thao tác. Mở khóa máy và thử lại.';
    } on TimeoutException {
      status = '$stage · Hết thời gian chờ GitHub. Hãy thử lại.';
    } on http.ClientException {
      status = '$stage · Kết nối mạng bị ngắt. Hãy thử lại.';
    } on FormatException {
      status = '$stage · Dữ liệu không đúng định dạng.';
    } catch (_) {
      status = '$stage · Chưa thể hoàn tất. Hãy thử lại.';
    } finally {
      busy = false;
      code = null;
      refresh();
    }
  }

  Future<void> sync() async {
    if (!enabled || working || googleOpen || googleBusy) return;
    working = true;
    refresh();
    try {
      final current = await store.read(key: 'auto');
      if (Platform.isIOS && current != null && !googleOpen) {
        await importGoogle(repo: jsonDecode(current)['id'], automatic: true);
      }
      if (!enabled || googleOpen) return;
      await syncLibrary((s) {
        if (enabled) {
          status = s;
          refresh();
        }
      });
    } finally {
      working = false;
      refresh();
    }
  }

  Future<void> list() async {
    step('Đọc danh sách kho private');
    repos = await api.repos(await tokenFor(api));
    connected = true;
    status = repos.isEmpty
        ? 'Chưa có kho private có quyền ghi. Tạo kho bên dưới.'
        : 'Chọn một kho bên dưới để bật sao lưu.';
  }

  Future<void> profile() async {
    step('Xác minh tài khoản GitHub');
    final info = await api.send(
      Uri.https('api.github.com', '/user'),
      token: await tokenFor(api),
    );
    user = info['login'];
    connected = true;
    await store.write(key: 'login', value: user);
    await list();
  }

  Future<void> open() async {
    final current = code;
    if (current == null) return;
    await Clipboard.setData(ClipboardData(text: current));
    await launchUrl(
      Uri.https('github.com', '/login/device'),
      mode: LaunchMode.externalApplication,
    );
  }

  Future<void> login() async {
    final now = ++attempt;
    step('Yêu cầu mã thiết bị');
    final device = await api.start();
    if (device['user_code'] == null) {
      throw GitFailure('GitHub chưa cấp mã thiết bị. Hãy thử lại.');
    }
    device['deadline'] =
        DateTime.now().millisecondsSinceEpoch +
        1000 * (device['expires_in'] as int);
    await store.write(key: 'pending', value: jsonEncode(device));
    code = device['user_code'];
    refresh();
    await open();
    await finish(device, now);
  }

  Future<void> finish(Map device, int now) async {
    code = device['user_code'];
    step('Chờ GitHub xác nhận');
    final auth = await api.poll(
      device,
      () => mounted && attempt == now,
      foreground: () =>
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
      reconnect: () => step('Đang kết nối lại với GitHub'),
    );
    if (!mounted || now != attempt) return;
    step('Lưu phiên đăng nhập');
    final current =
        await store.read(key: 'auto') ?? await store.read(key: 'selected');
    if (current != null) {
      final config = jsonDecode(current);
      final git = GitHub(config['repo'], auth['access_token'], client)
        ..identity = config['id'];
      await git.check(await store.read(key: 'auto') != null);
      final key = await journal.load(config['id']);
      if (key != null) {
        await Archive(git, key, () async => true, readOnly: true).verifyRoot();
      }
    }
    if (!mounted || now != attempt) return;
    await saveAuth(auth);
    await store.delete(key: 'pending');
    code = null;
    if (mounted) widget.onSetup();
    await profile();
  }

  Future<void> select(String full) async {
    FocusManager.instance.primaryFocus?.unfocus();
    step('Kiểm tra quyền ghi $full');
    final git = GitHub(full, await tokenFor(api), client);
    await git.check(true);
    final id = git.identity!;
    final previous = await journal.load(id);
    step('Kiểm tra kho đã mã hóa');
    final existing = await readMaybe(git, rootPath) != null;
    final needKey = existing && previous == null;
    var key = previous ?? (existing ? '' : base64Url.encode(randomBytes(32)));
    if (!mounted) return;
    final yes = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bật sao lưu tự động?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Gửi toàn bộ ảnh và video được cấp quyền, kể cả mục mới, đến $full. Có thể dùng dữ liệu di động và tải bản gốc từ iCloud.',
              ),
              const SizedBox(height: 14),
              if (needKey)
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'v2'),
                  icon: const Icon(Icons.shield_outlined),
                  label: const Text('Nhập gói khóa V2'),
                ),
              if (existing && Platform.isIOS)
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(ctx, 'file'),
                  icon: const Icon(Icons.key),
                  label: Text(needKey ? 'Nhập tệp khóa' : 'Quản lý tệp khóa'),
                ),
              if (needKey)
                TextField(
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  onChanged: (s) => key = s.trim(),
                  decoration: const InputDecoration(
                    labelText: 'Khóa khôi phục kho cũ',
                  ),
                )
              else if (previous == null) ...[
                const Text(
                  'Lưu khóa này vào trình quản lý mật khẩu. Mất khóa sẽ không thể khôi phục dữ liệu.',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  key,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'enable'),
            child: Text(
              needKey
                  ? 'Xác minh và bật'
                  : previous == null
                  ? 'Đã lưu khóa, bật sao lưu'
                  : 'Bật sao lưu',
            ),
          ),
        ],
      ),
    );
    if (yes == 'file' || yes == 'v2') {
      if (!mounted) return;
      final unlocked = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => yes == 'v2'
              ? SecurityCenter(repo: full, id: id)
              : KeyScreen(repo: full, id: id),
        ),
      );
      if (unlocked == true) {
        await store.write(
          key: 'selected',
          value: jsonEncode({'repo': full, 'id': id, 'session': newId()}),
        );
        progress.value = ('', CloudState.pending);
        libraryChanged.value++;
        repo = full;
        status =
            'Đã mở kho. Vào Thư viện → GitHub để xem ảnh. Sao lưu tự động vẫn tắt.';
      } else {
        status = 'Chưa thay đổi chế độ sao lưu.';
      }
      return;
    }
    if (yes != 'enable') {
      status = 'Chưa bật sao lưu.';
      return;
    }
    step('Xác minh khóa khôi phục');
    if (previous == null && key.startsWith('v2:')) {
      throw const FormatException();
    }
    Kcv.decode(key);
    if (!existing && previous == null) {
      await store.write(key: 'key.$id', value: key);
    }
    step(existing ? 'Mở kho đã có' : 'Khởi tạo kho mã hóa');
    await Archive(git, key, () async => true).verifyRoot(create: !existing);
    if (existing && previous == null) {
      await store.write(key: 'key.$id', value: key);
    }
    await store.write(
      key: 'auto',
      value: jsonEncode({'repo': full, 'id': id, 'session': newId()}),
    );
    await store.write(
      key: 'selected',
      value: await store.read(key: 'auto'),
    );
    progress.value = ('', CloudState.pending);
    libraryChanged.value++;
    enabled = true;
    repo = full;
    refresh();
    try {
      await schedule();
      await readBackground();
      warning = '';
    } catch (_) {
      warning = 'Chưa đặt được lịch nền. Đồng bộ khi mở ứng dụng.';
    }
    unawaited(sync());
  }

  Future<void> pause() async {
    final config = await store.read(key: 'auto');
    if (config != null) await store.write(key: 'selected', value: config);
    await store.delete(key: 'auto');
    enabled = false;
    status = 'Đã tạm dừng. Bản sao trên GitHub vẫn được giữ.';
    refresh();
    try {
      if (Platform.isIOS) await backgroundChannel.invokeMethod<void>('cancel');
      await Workmanager().cancelByUniqueName(task);
    } catch (_) {}
  }

  Future<void> logout() async {
    final current = await store.read(key: 'selected');
    await pause();
    if (current != null) {
      await store.delete(key: 'takeout.${jsonDecode(current)['id']}');
    }
    await store.delete(key: 'pending');
    await store.delete(key: 'oauth');
    connected = false;
    await store.delete(key: 'login');
    await store.delete(key: 'selected');
    googleStatus.value = '';
    failedTags.clear();
    progress.value = ('', CloudState.unknown);
    libraryChanged.value++;
    user = null;
    repos = [];
    repo = null;
    status = 'Đã ngắt kết nối trên máy. Khóa kho vẫn được lưu an toàn.';
  }

  @override
  Widget build(BuildContext context) {
    final action = busy || working;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 30),
      children: [
        if (widget.visible)
          GroupBox([
            ListTile(
              leading: CircleAvatar(
                backgroundColor: (enabled ? secureAccent : intelligence)
                    .withValues(alpha: .15),
                child: Icon(
                  enabled ? Icons.shield_outlined : Icons.cloud_outlined,
                  color: enabled
                      ? Theme.of(context).colorScheme.secondary
                      : Theme.of(context).colorScheme.primary,
                ),
              ),
              title: Text(
                enabled
                    ? 'Sao lưu tự động đang bật'
                    : repo == null
                    ? 'Chưa kết nối kho'
                    : 'Sao lưu đang tạm dừng',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(repo ?? 'Kết nối GitHub để bảo vệ ảnh'),
            ),
          ]),
        if (enabled && widget.visible)
          QueueSummary(
            key: ValueKey(repo),
            retry: action ? null : sync,
            pause: busy ? null : () => run(pause),
          ),
        ListTile(
          leading: const Icon(Icons.shield_outlined),
          title: const Text('Trung tâm bảo mật'),
          trailing: const Icon(Icons.chevron_right),
          onTap: action
              ? null
              : () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SecurityCenter(
                      reconnect: () {
                        if (mounted) run(login);
                      },
                    ),
                  ),
                ),
        ),
        if (repo != null && widget.visible)
          GroupBox([
            StorageSummary(key: ValueKey((repo, working)), repo: repo!),
            if (Platform.isIOS)
              entry(
                Icons.restore,
                'Khôi phục Vault',
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RestoreHub(showBackup: widget.showBackup),
                  ),
                ),
              ),
          ]),
        Card(
          color: Theme.of(context).colorScheme.surface,
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!enabled)
                  const Icon(Icons.cloud_done_outlined, size: 40, color: sea),
                const SizedBox(height: 12),
                Text(
                  user == null
                      ? 'Kết nối GitHub'
                      : enabled
                      ? 'Đang bật sao lưu'
                      : connected
                      ? 'Đã kết nối GitHub · @$user'
                      : '@$user',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                if (user == null || code != null) ...[
                  const Text(
                    'Dán mã đã sao chép trên GitHub. Quyền repo có thể cho phép truy cập các kho khác.',
                  ),
                  if (code != null) ...[
                    SelectableText(
                      code!,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    TextButton(
                      onPressed: open,
                      child: const Text('Sao chép và mở lại GitHub'),
                    ),
                    TextButton(
                      onPressed: () {
                        unawaited(store.delete(key: 'pending'));
                        attempt++;
                        code = null;
                        refresh();
                      },
                      child: const Text('Hủy đăng nhập'),
                    ),
                  ] else
                    FilledButton(
                      onPressed: action ? null : () => run(login),
                      child: const Text('Đăng nhập GitHub'),
                    ),
                ],
                if (repo != null)
                  Text(
                    repo!,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                if (action)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: LinearProgressIndicator(),
                  ),
                if (status.isNotEmpty) Text(status),
                if (user == null && !action && status.isNotEmpty)
                  TextButton(
                    onPressed: () => run(() async {
                      if (await store.read(key: 'oauth') != null) {
                        await profile();
                        return;
                      }
                      final pending = await store.read(key: 'pending');
                      if (pending != null &&
                          jsonDecode(pending)['deadline'] >
                              DateTime.now().millisecondsSinceEpoch) {
                        await finish(jsonDecode(pending), ++attempt);
                        return;
                      }
                      await login();
                    }),
                    child: const Text('Kiểm tra lại phiên đăng nhập'),
                  ),
                if (warning.isNotEmpty) Text(warning),
                if (enabled) ...[
                  ValueListenableBuilder<String>(
                    valueListenable: aiProgress,
                    builder: (_, text, child) =>
                        text.isEmpty ? const SizedBox.shrink() : Text(text),
                  ),
                  const SizedBox(height: 10),
                  if (Platform.isIOS) ...[
                    ValueListenableBuilder<bool>(
                      valueListenable: wifiOnly,
                      builder: (_, wifi, _) => SwitchListTile.adaptive(
                        title: const Text('Chỉ chạy nền khi có Wi-Fi'),
                        activeTrackColor: sea,
                        value: wifi,
                        onChanged: (v) async {
                          await prefs.setBool('bgWifi', v);
                          wifiOnly.value = v;
                          await readBackground();
                        },
                      ),
                    ),
                    SwitchListTile.adaptive(
                      title: const Text('Chỉ chạy nền khi cắm sạc'),
                      value: power,
                      onChanged: (v) async {
                        await prefs.setBool('bgPower', v);
                        if (mounted) setState(() => power = v);
                        await queueProcessing();
                        await readBackground();
                      },
                    ),
                    if (developerMode.value)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.schedule),
                        title: const Text('Trạng thái chạy nền'),
                        subtitle: Text(bgInfo),
                        trailing: const Icon(Icons.refresh),
                        onTap: () async {
                          await queueProcessing();
                          await readBackground();
                        },
                      ),
                    const Text(
                      'Khi mở app, sao lưu có thể dùng dữ liệu di động.',
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
        if (Platform.isIOS)
          ValueListenableBuilder<String>(
            valueListenable: googleStatus,
            builder: (_, message, child) => ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Google Photos'),
              subtitle: message.isEmpty ? null : Text(message),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const TakeoutScreen()),
              ),
            ),
          ),
        if (user != null && Platform.isIOS) const KeyTile(),
        if (user != null && Platform.isIOS)
          ListTile(
            leading: const Icon(Icons.verified_user_outlined),
            title: const Text('Kiểm tra kho GitHub'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FreeSpace(audit: true)),
            ),
          ),
        if (user != null && Platform.isIOS)
          ListTile(
            leading: const Icon(Icons.cleaning_services_outlined),
            title: const Text('Giải phóng dung lượng'),
            subtitle: const Text('Quét và xóa tất cả mục đã xác minh'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FreeSpace()),
            ),
          ),
        if (user != null && !enabled) ...[
          if (!connected && !action)
            TextButton(
              onPressed: () => run(profile),
              child: const Text('Thử lại kết nối'),
            ),
          if (repo != null)
            FilledButton(
              onPressed: action ? null : () => run(() => select(repo!)),
              child: const Text('Tiếp tục sao lưu'),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: TextField(
              controller: name,
              onChanged: (_) => refresh(),
              enabled: !action,
              decoration: InputDecoration(
                labelText: 'Tên kho mới',
                border: const OutlineInputBorder(),
                suffixIcon: TextButton(
                  onPressed: action
                      ? null
                      : () => run(() async {
                          final target = name.text.trim();
                          final match = repos
                              .where(
                                (r) =>
                                    r.toLowerCase() ==
                                    '$user/$target'.toLowerCase(),
                              )
                              .firstOrNull;
                          if (match != null) {
                            await select(match);
                            return;
                          }
                          step('Tạo kho private');
                          final full = await api.create(
                            await tokenFor(api),
                            name.text.trim(),
                          );
                          repos.insert(0, full);
                          await select(full);
                        }),
                  child: Text(
                    repos.any(
                          (r) =>
                              r.toLowerCase() ==
                              '$user/${name.text.trim()}'.toLowerCase(),
                        )
                        ? 'Dùng kho này'
                        : 'Tạo private',
                  ),
                ),
              ),
            ),
          ),
          ListTile(
            title: const Text('Hoặc chọn kho private'),
            trailing: IconButton(
              onPressed: action ? null : () => run(list),
              icon: const Icon(Icons.refresh),
            ),
          ),
          for (final r in repos)
            ListTile(
              leading: const Icon(Icons.lock_outline),
              title: Text(r),
              trailing: const Icon(Icons.chevron_right),
              onTap: action ? null : () => run(() => select(r)),
            ),
        ],
        if (user != null)
          TextButton(
            onPressed: action ? null : () => run(logout),
            child: Text('Ngắt kết nối @$user'),
          ),
      ],
    );
  }
}
