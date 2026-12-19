import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import '../kcv.dart';

String freshKey() => base64Url.encode(randomBytes(32));
String bare(String key) => base64Url.encode(Kcv.decode(key));
final _aes = AesGcm.with256bits();
Future<String> _wrap(String kek, String value, String label) async {
  final box = await _aes.encrypt(
    Kcv.decode(value),
    secretKey: SecretKey(Kcv.decode(kek)),
    aad: utf8.encode(label),
  );
  return base64Url.encode(box.concatenation());
}

Future<String> _open(String kek, String box, String label) async {
  final raw = base64Url.decode(box);
  if (raw.length != 60) throw const FormatException();
  final clear = await _aes.decrypt(
    SecretBox.fromConcatenation(raw, nonceLength: 12, macLength: 16),
    secretKey: SecretKey(Kcv.decode(kek)),
    aad: utf8.encode(label),
  );
  return base64Url.encode(clear);
}

Future<String> _password(String pass, String salt) async {
  if (pass.trim().runes.length < 12 || base64Url.decode(salt).length != 16) {
    throw const FormatException();
  }
  final key =
      await Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: 600000,
        bits: 256,
      ).deriveKey(
        secretKey: SecretKey(utf8.encode(pass)),
        nonce: base64Url.decode(salt),
      );
  return base64Url.encode(await key.extractBytes());
}

// The encrypted legacy root keeps all existing object IDs and indexes stable.
class KeyRing {
  final String vault, salt, password, recovery, root, content;
  final int version;
  const KeyRing._(
    this.vault,
    this.version,
    this.salt,
    this.password,
    this.recovery,
    this.root,
    this.content,
  );
  String get label => 'kcv/keyring/2/$vault/$version';
  String get portable => jsonEncode([
    'KCV2',
    vault,
    version,
    salt,
    password,
    recovery,
    root,
    content,
  ]);
  factory KeyRing.parse(String raw) {
    if (raw.length > 4096) throw const FormatException();
    final a = jsonDecode(raw) as List;
    if (a.length != 8 || a[0] != 'KCV2' || a[2] is! int || a[2] < 1) {
      throw const FormatException();
    }
    parseId(a[1]);
    return KeyRing._(a[1], a[2], a[3], a[4], a[5], a[6], a[7]);
  }
  static Future<KeyRing> create(
    String old,
    String pass,
    String recoveryKey, {
    KeyRing? previous,
  }) async {
    final vault = previous?.vault ?? newId(),
        version = (previous?.version ?? 0) + 1;
    final label = 'kcv/keyring/2/$vault/$version';
    final master = freshKey(), salt = base64Url.encode(randomBytes(16));
    final dataRoot = previous == null ? freshKey() : old.split(':').last;
    if (previous != null && !old.startsWith('v2:')) {
      throw StateError('Missing V2 key');
    }
    final ring = KeyRing._(
      vault,
      version,
      salt,
      await _wrap(await _password(pass, salt), master, '$label/password/$salt'),
      await _wrap(recoveryKey, master, '$label/recovery'),
      await _wrap(master, bare(old), '$label/root'),
      await _wrap(master, dataRoot, '$label/content'),
    );
    if (await ring.withRecovery(recoveryKey) != master ||
        await ring.runtimeKey(master) != 'v2:${bare(old)}:$dataRoot') {
      throw StateError('Key verification');
    }
    return ring;
  }

  Future<String> withPassword(String pass) async =>
      _open(await _password(pass, salt), password, '$label/password/$salt');
  Future<String> withRecovery(String key) =>
      _open(key, recovery, '$label/recovery');
  Future<String> dataKey(String master) => _open(master, root, '$label/root');
  Future<String> runtimeKey(String master) async {
    final legacy = await dataKey(master);
    final contentKey = await _open(master, content, '$label/content');
    return 'v2:$legacy:$contentKey';
  }

  Future<KeyRing> changePassword(String master, String pass) async {
    await dataKey(master);
    final next = base64Url.encode(randomBytes(16));
    return KeyRing._(
      vault,
      version,
      next,
      await _wrap(await _password(pass, next), master, '$label/password/$next'),
      recovery,
      root,
      content,
    );
  }

  Future<KeyRing> changeRecovery(String master, String key) async {
    await dataKey(master);
    return KeyRing._(
      vault,
      version,
      salt,
      password,
      await _wrap(key, master, '$label/recovery'),
      root,
      content,
    );
  }

  Future<String> bind(int repo, String device, String master) async {
    await dataKey(master);
    return jsonEncode([
      portable,
      await _wrap(device, master, 'device/$repo/$portable'),
    ]);
  }

  static Future<(KeyRing, String)> unlock(
    String raw,
    int repo,
    String device,
  ) async {
    final parts = jsonDecode(raw) as List;
    final ring = KeyRing.parse(parts[0]);
    final master = await _open(
      device,
      parts[1],
      'device/$repo/${ring.portable}',
    );
    await ring.dataKey(master);
    return (ring, master);
  }

  Future<String> backup(String master) async {
    await dataKey(master);
    final mac = await Hmac.sha256().calculateMac(
      utf8.encode('kcv/portable/2/$portable'),
      secretKey: SecretKey(Kcv.decode(master)),
    );
    return base64Url.encode(
      utf8.encode(jsonEncode([portable, base64Url.encode(mac.bytes)])),
    );
  }

  static Future<(KeyRing, String)> restore(
    String file,
    String credential, {
    required bool recovery,
  }) async {
    if (file.length > 8192) throw const FormatException();
    final parts = jsonDecode(utf8.decode(base64Url.decode(file))) as List;
    final ring = KeyRing.parse(parts[0]);
    final master = recovery
        ? await ring.withRecovery(credential)
        : await ring.withPassword(credential);
    if (await ring.backup(master) != file) throw const FormatException();
    return (ring, master);
  }
}

class KeyJournal {
  final Future<String?> Function(String) read;
  final Future<void> Function(String, String) write;
  final Future<void> Function(String) remove;
  KeyJournal(this.read, this.write, this.remove);
  Future<String?> load(int id) async {
    final raw = await read('key.$id');
    if (raw == null || !raw.startsWith('[')) return raw;
    final (ring, master) = await KeyRing.unlock(
      raw,
      id,
      (await read('device.v2.$id'))!,
    );
    return ring.runtimeKey(master);
  }

  Future<void> activate(
    int id,
    String? expected,
    KeyRing ring,
    String master,
    String dataKey,
  ) async {
    final deviceSlot = 'device.v2.$id',
        keySlot = 'key.$id',
        stage = 'pending.v2.$id';
    if (await read(keySlot) != expected) throw StateError('Vault changed');
    var device = await read(deviceSlot);
    if (device == null) {
      if (expected?.startsWith('[') == true) throw StateError('Missing device');
      device = freshKey();
      await write(deviceSlot, device);
    }
    final raw = await ring.bind(id, device, master);
    await write(stage, raw);
    final staged = await read(stage);
    if (staged != raw) throw StateError('Staging failed');
    final (check, m) = await KeyRing.unlock(
      staged!,
      id,
      (await read(deviceSlot))!,
    );
    final verified = await check.runtimeKey(m);
    if ((dataKey.startsWith('v2:')
            ? verified != dataKey
            : bare(verified) != dataKey) ||
        await read(keySlot) != expected) {
      throw StateError('Verification failed');
    }
    // One secure-storage record is the commit point.
    await write(keySlot, raw);
    if (await read(keySlot) != raw) throw StateError('Commit failed');
    await remove(stage);
  }
}
