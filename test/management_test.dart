@TestOn('vm')
library;

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:kct_vault/queue_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:kct_vault/vault_lock.dart';
import 'package:kct_vault/vault_settings.dart';
import 'package:kct_vault/vault_storage.dart';
import 'package:kct_vault/sync.dart';

void main() {
  testWidgets(
    'queue counts verified items exactly once and isolates other events',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final model = DeviceQueue();
      await tester.pump();
      model.items['local'] = AssetEntity(
        id: 'fake',
        typeInt: 1,
        width: 100,
        height: 100,
      );
      model.states['local'] = CloudState.pending;
      progress.value = ('local', CloudState.uploading);
      expect(model.saved, 0);
      progress.value = ('local', CloudState.failed);
      expect(model.saved, 0);
      progress.value = ('local', CloudState.saved);
      model.update();
      expect(model.saved, 1);
      progress.value = ('other', CloudState.uploading);
      progress.value = ('other', CloudState.saved);
      expect(model.saved, 1);
      model.dispose();
      progress.value = ('', CloudState.unknown);
    },
  );

  for (final mode in ['always', 'once']) {
    testWidgets(
      'lock $mode covers every route until successful device authentication',
      (tester) async {
        FlutterSecureStorage.setMockInitialValues({'ui.lock': mode});
        var ok = false;
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(auth, (call) async => ok);
        addTearDown(() => messenger.setMockMethodCallHandler(auth, null));
        await tester.pumpWidget(
          MaterialApp(
            builder: (_, child) => VaultGate(child: child!),
            home: const Scaffold(body: Text('private')),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('private'), findsNothing);
        await tester.tap(find.text('Mở khóa Vault'));
        await tester.pumpAndSettle();
        expect(find.text('private'), findsNothing);
        ok = true;
        await tester.tap(find.text('Mở khóa Vault'));
        await tester.pumpAndSettle();
        expect(find.text('private'), findsOneWidget);
        expect(
          await store.read(key: 'ui.lock'),
          mode == 'always' ? 'always' : null,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(
          find.text('private'),
          mode == 'always' ? findsNothing : findsOneWidget,
        );
      },
    );
  }
  testWidgets('security and restore fit a compact phone', (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    FlutterSecureStorage.setMockInitialValues({});
    for (final page in [const SecurityPage(), RestoreHub(showBackup: () {})]) {
      await tester.pumpWidget(MaterialApp(home: page));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
