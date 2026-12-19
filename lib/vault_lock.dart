import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'sync.dart';
import 'vault_design.dart';

final locked = ValueNotifier(false);
final automaticLock = ValueNotifier(false);
const auth = MethodChannel('kcv/keys');
Future<bool> authenticate() async {
  try {
    return await auth.invokeMethod<bool>('unlockVault') == true;
  } catch (_) {
    return false;
  }
}

Widget protectApp(BuildContext context, Widget? child) =>
    Platform.isIOS ? VaultGate(child: child!) : child!;

class VaultGate extends StatefulWidget {
  final Widget child;
  const VaultGate({super.key, required this.child});
  @override
  State<VaultGate> createState() => _VaultGateState();
}

class _VaultGateState extends State<VaultGate> with WidgetsBindingObserver {
  bool opened = false, ready = false, busy = false, failed = false;
  int epoch = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  Future<void> load() async {
    try {
      final mode = await store.read(key: 'ui.lock');
      automaticLock.value = mode == 'always';
      locked.value = mode != null;
      if (mounted) {
        setState(() {
          ready = true;
          opened = mode == null;
          failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      epoch++;
      if (automaticLock.value) locked.value = true;
    }
  }

  Future<void> unlock() async {
    final attempt = epoch;
    setState(() => busy = true);
    try {
      if (await authenticate() && attempt == epoch) {
        if (!automaticLock.value) await store.delete(key: 'ui.lock');
        if (attempt == epoch) {
          opened = true;
          locked.value = false;
        }
      }
    } catch (_) {
      /* Stay locked on keychain errors. */
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: locked,
    builder: (_, blocked, child) => Stack(
      fit: StackFit.expand,
      children: [
        if (ready && (!blocked || opened))
          ExcludeFocus(
            excluding: blocked,
            child: Offstage(offstage: blocked, child: child),
          ),
        if (!ready || blocked)
          Material(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Brand(),
                    const SizedBox(height: 26),
                    if (failed)
                      primary('Thử đọc lại Keychain', Icons.refresh, load)
                    else if (!ready)
                      const CircularProgressIndicator()
                    else
                      primary(
                        'Mở khóa Vault',
                        Icons.lock_open,
                        busy ? null : unlock,
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
    child: widget.child,
  );
}
