import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_web/web_only.dart' as gis;
import 'mapping.dart';

final _email = ValueNotifier<String?>(null);
Future<void>? _ready;
int _epoch = 0;
Widget googleSession() => const _Session();
void closeGoogleSession() {
  _epoch++;
  _email.value = null;
  if (_ready != null) {
    unawaited(GoogleSignIn.instance.signOut().catchError((Object _) {}));
  }
}

class _Session extends StatefulWidget {
  const _Session();
  @override
  State<_Session> createState() => _SessionState();
}

class _SessionState extends State<_Session> {
  bool pending = false, failed = false;
  Future<void> open() async {
    final epoch = ++_epoch;
    setState(() {
      pending = true;
      failed = false;
    });
    StreamSubscription<GoogleSignInAuthenticationEvent>? events;
    try {
      final sdk = GoogleSignIn.instance;
      await (_ready ??= sdk.initialize(
        clientId: webClient,
      )).timeout(const Duration(seconds: 15));
      if (!mounted || epoch != _epoch) return;
      final result = await showDialog<String>(
        context: context,
        builder: (dialog) {
          events ??= sdk.authenticationEvents.listen(
            (event) {
              if (dialog.mounted &&
                  ModalRoute.of(dialog)?.isCurrent == true &&
                  event is GoogleSignInAuthenticationEventSignIn) {
                Navigator.pop(dialog, event.user.email);
              }
            },
            onError: (Object _) {
              if (dialog.mounted && ModalRoute.of(dialog)?.isCurrent == true) {
                Navigator.pop(dialog, '');
              }
            },
          );
          return AlertDialog(
            title: const Text('Đăng nhập Google'),
            content: SizedBox(
              width: 280,
              height: 50,
              child: gis.renderButton(),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Hủy'),
              ),
            ],
          );
        },
      );
      if (epoch == _epoch && result != null) {
        if (result.isEmpty) {
          failed = true;
        } else {
          _email.value = result;
        }
      }
    } catch (_) {
      failed = true;
      _ready = null;
    } finally {
      await events?.cancel();
      if (mounted) setState(() => pending = false);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _email,
    builder: (_, email, _) => ListTile(
      title: Text(email ?? 'Đăng nhập Google'),
      subtitle: Text(
        failed
            ? 'Không thể mở Google trên tên miền này'
            : 'Chỉ trong phiên web',
      ),
      onTap: pending ? null : open,
      trailing: email == null
          ? null
          : IconButton(
              tooltip: 'Đăng xuất Google',
              onPressed: closeGoogleSession,
              icon: const Icon(Icons.logout),
            ),
    ),
  );
}
