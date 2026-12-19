import 'identity/mobile.dart';
import 'design_system/vault_theme.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'vault_design.dart';
import 'vault_lock.dart';
import 'key_screen.dart';
import 'sync.dart';
import 'cloud_status.dart';
import 'vault_storage.dart';

final wifiOnly = ValueNotifier(true);

class VaultSettings extends StatefulWidget {
  final VoidCallback backup, smart, advanced, memories;
  final String permission;
  const VaultSettings({
    super.key,
    required this.backup,
    required this.smart,
    required this.memories,
    required this.advanced,
    required this.permission,
  });
  @override
  State<VaultSettings> createState() => _VaultSettingsState();
}

class _VaultSettingsState extends State<VaultSettings> {
  String? login, repo;
  bool enabled = false, loaded = false;
  @override
  void initState() {
    super.initState();
    read();
  }

  Future<void> read() async {
    try {
      login = await store.read(key: 'login');
      repo = jsonDecode(await selected() ?? '{}')['repo'];
      enabled = await store.read(key: 'auto') != null;
      wifiOnly.value = await prefs.getBool('bgWifi') ?? true;
      if (mounted) setState(() => loaded = true);
    } catch (_) {
      if (mounted) setState(() => login = 'Không đọc được Keychain');
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
    children: [
      const SizedBox(height: 6),
      GroupBox([
        ListTile(
          leading: const CircleAvatar(
            backgroundColor: sea,
            child: Icon(Icons.person, color: Colors.white),
          ),
          title: Text(
            login ?? (loaded ? 'Đăng nhập GitHub' : 'Đang đọc tài khoản…'),
          ),
          subtitle: login == null ? null : const Text('GitHub'),
          trailing: const Icon(Icons.chevron_right),
          onTap: widget.backup,
        ),
        if (Platform.isIOS || Platform.isAndroid) const GoogleTile(),
      ]),
      GroupBox([
        entry(
          Icons.layers_outlined,
          repo == null ? 'Chọn kho riêng' : 'Kho đã chọn',
          widget.backup,
          detail: repo,
        ),
      ]),
      GroupBox([
        entry(
          Icons.cloud_upload_outlined,
          'Tự động sao lưu',
          widget.backup,
          end: Text(
            !loaded
                ? '…'
                : enabled
                ? 'Bật  ›'
                : 'Tắt  ›',
            style: const TextStyle(color: sea, fontWeight: FontWeight.bold),
          ),
        ),
        if (Platform.isIOS)
          ValueListenableBuilder<bool>(
            valueListenable: wifiOnly,
            builder: (_, value, _) => SwitchListTile.adaptive(
              secondary: const Icon(Icons.wifi),
              title: const Text('Sao lưu nền chỉ qua Wi-Fi'),
              activeTrackColor: sea,
              value: value,
              onChanged: !loaded
                  ? null
                  : (v) async {
                      await prefs.setBool('bgWifi', v);
                      wifiOnly.value = v;
                    },
            ),
          ),
      ]),
      GroupBox([
        if (Platform.isIOS) ...[
          entry(
            Icons.shield_outlined,
            'Bảo mật',
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SecurityPage()),
            ),
          ),
          const KeyTile(),
        ],
        entry(Icons.storage_rounded, 'Dung lượng', () => storagePage(context)),
      ]),
      GroupBox([
        entry(Icons.photo_album_outlined, 'Kỷ niệm', widget.memories),
        entry(
          Icons.auto_awesome_outlined,
          'AI và album thông minh',
          widget.smart,
        ),
        entry(
          Icons.photo_library_outlined,
          'Quyền truy cập Ảnh',
          PhotoManager.openSetting,
          detail: widget.permission,
        ),
      ]),
      GroupBox([
        ValueListenableBuilder(
          valueListenable: appearance,
          builder: (_, mode, _) => ListTile(
            leading: const Icon(Icons.contrast),
            title: const Text('Giao diện'),
            subtitle: DropdownButton<ThemeMode>(
              isExpanded: true,
              value: mode,
              items: [
                for (final item in appearanceNames.entries)
                  DropdownMenuItem(value: item.key, child: Text(item.value)),
              ],
              onChanged: (value) async {
                if (value == null) return;
                appearance.value = value;
                await prefs.setString('appearance.v2', value.name);
              },
            ),
          ),
        ),
      ]),
      ValueListenableBuilder(
        valueListenable: developerMode,
        builder: (_, enabled, _) => ExpansionTile(
          title: const Text('Nâng cao'),
          children: [
            SwitchListTile.adaptive(
              title: const Text('Chế độ nhà phát triển'),
              value: enabled,
              onChanged: (v) async {
                developerMode.value = v;
                await prefs.setBool('ui.developer', v);
              },
            ),
            if (enabled)
              entry(
                Icons.build_outlined,
                'Công cụ kiểm thử thủ công',
                widget.advanced,
              ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      const Center(
        child: Text('KCT Vault 0.8.4', style: TextStyle(color: Colors.grey)),
      ),
    ],
  );
}

class SecurityPage extends StatefulWidget {
  const SecurityPage({super.key});
  @override
  State<SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends State<SecurityPage> {
  bool busy = false;
  String message = '';
  Future<void> change(bool? enable) async {
    setState(() {
      busy = true;
      message = '';
    });
    try {
      if (enable == null) {
        if (await auth.invokeMethod<bool>('canLock') != true) {
          message = 'Hãy đặt mật mã cho iPhone trước khi khóa Vault.';
          return;
        }
        if (!automaticLock.value) {
          await store.write(key: 'ui.lock', value: 'once');
        }
        locked.value = true;
      } else {
        if (!await authenticate()) {
          message = 'Chưa xác thực. Cài đặt vẫn giữ nguyên.';
          return;
        }
        if (enable) {
          await store.write(key: 'ui.lock', value: 'always');
        } else {
          await store.delete(key: 'ui.lock');
        }
        automaticLock.value = enable;
        if (enable &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.paused) {
          locked.value = true;
        }
      }
    } catch (_) {
      message = 'Không lưu được cài đặt bảo mật. Hãy thử lại.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Brand(section: 'Quản lý')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Bảo mật', style: heading),
        const SizedBox(height: 16),
        GroupBox([
          SwitchListTile.adaptive(
            activeTrackColor: sea,
            secondary: const Icon(Icons.face_outlined),
            title: const Text('Tự động khóa'),
            subtitle: const Text('Khi mở app hoặc trở lại từ nền'),
            value: automaticLock.value,
            onChanged: busy ? null : change,
          ),
        ]),
        const GroupBox([KeyTile()]),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xffffeee9),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const ListTile(
            contentPadding: EdgeInsets.all(14),
            leading: Icon(
              Icons.warning_amber_rounded,
              color: Color(0xffa31d13),
            ),
            title: Text(
              'Hãy giữ khóa khôi phục.',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Color(0xff991b10),
              ),
            ),
            subtitle: Text(
              'Cất tệp khóa và mật khẩu ở hai nơi riêng. Khóa app vẫn cho phép sao lưu nền.',
              style: TextStyle(color: Color(0xff542922)),
            ),
          ),
        ),
        if (message.isNotEmpty) Text(message),
        const SizedBox(height: 24),
        primary(
          'Khóa Vault',
          Icons.lock_outline,
          busy ? null : () => change(null),
        ),
      ],
    ),
  );
}
