import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';

const envelopeOverhead = 104;
const limit = 8388608;
Uint8List randomBytes(int n) {
  final rng = Random.secure();
  return Uint8List.fromList(List.generate(n, (_) => rng.nextInt(256)));
}

String newId() =>
    randomBytes(16).map((v) => v.toRadixString(16).padLeft(2, '0')).join();
List<int> parseId(String id) {
  if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(id)) {
    throw FormatException('Mã đối tượng không hợp lệ');
  }
  return List.generate(
    16,
    (i) => int.parse(id.substring(i * 2, i * 2 + 2), radix: 16),
  );
}

class Kcv {
  final aes = AesGcm.with256bits();
  final List<int> salt;
  final SecretKey recovery;
  final SecretKey? contentRoot;
  final bool useEnvelope;
  Kcv(String id, String key)
    : useEnvelope = key.startsWith("v2:"),
      salt = parseId(id),
      contentRoot = key.startsWith("v2:")
          ? SecretKey(decode(key.split(":").last))
          : null,
      recovery = SecretKey(decode(key));
  static List<int> decode(String key) {
    if (key.startsWith("v2:")) {
      final parts = key.split(':');
      if (parts.length != 3) throw const FormatException();
      decode(parts.last);
      key = parts[1];
    }
    final bytes = base64Url.decode(key);
    if (bytes.length != 32 || base64Url.encode(bytes) != key) {
      throw FormatException();
    }
    return bytes;
  }

  Future<SecretKey> derive() async {
    final hk = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    Future<SecretKey> step(SecretKey key, String role) => hk.deriveKey(
      secretKey: key,
      nonce: salt,
      info: utf8.encode('kcv/v1/$role'),
    );
    return step(await step(recovery, 'master'), 'content');
  }

  Uint8List header(int n) {
    if (n < 1 || n > limit) throw FormatException();
    final h = Uint8List(16)..setAll(0, [75, 67, 86, 33, 1, 1, 0, 1]);
    ByteData.sublistView(h).setUint32(12, n);
    return h;
  }

  Future<Uint8List> seal(Uint8List plain) async {
    if (useEnvelope) return sealEnvelope(plain);
    final h = header(plain.length);
    final box = await aes.encrypt(
      plain,
      secretKey: await derive(),
      nonce: randomBytes(12),
      aad: [...h, ...salt],
    );
    final result = Uint8List(plain.length + 44)
      ..setAll(0, h)
      ..setAll(16, box.nonce)
      ..setAll(28, box.cipherText)
      ..setAll(28 + plain.length, box.mac.bytes);
    return result;
  }

  Future<SecretKey> _wrappingKey() =>
      Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
        secretKey: contentRoot ?? (throw const FormatException()),
        nonce: salt,
        info: utf8.encode('kcv/v2/object-wrap'),
      );

  Future<Uint8List> sealEnvelope(Uint8List plain, {int generation = 1}) async {
    if (generation < 1 || generation > 0xffffffff) {
      throw const FormatException();
    }
    final h = header(plain.length)..[4] = 2;
    ByteData.sublistView(h).setUint32(8, generation);
    final dek = await aes.newSecretKey();
    final wrapped = await aes.encrypt(
      await dek.extractBytes(),
      secretKey: await _wrappingKey(),
      aad: [...h, ...salt],
    );
    final body = await aes.encrypt(
      plain,
      secretKey: dek,
      aad: [...h, ...salt, ...wrapped.concatenation()],
    );
    return (BytesBuilder(copy: false)
          ..add(h)
          ..add(wrapped.concatenation())
          ..add(body.concatenation()))
        .takeBytes();
  }

  Future<Uint8List> rotateDataKey(Uint8List blob) async {
    final plain = await open(blob);
    final generation = blob[4] == 2
        ? ByteData.sublistView(blob).getUint32(8)
        : 0;
    return sealEnvelope(plain, generation: generation + 1);
  }

  Future<Uint8List> _openEnvelope(Uint8List blob) async {
    final h = header(blob.length - envelopeOverhead)..[4] = 2;
    final generation = ByteData.sublistView(blob).getUint32(8);
    if (generation == 0) throw const FormatException();
    ByteData.sublistView(h).setUint32(8, generation);
    for (var i = 0; i < h.length; i++) {
      if (blob[i] != h[i]) throw const FormatException();
    }
    SecretBox box(Uint8List bytes) =>
        SecretBox.fromConcatenation(bytes, nonceLength: 12, macLength: 16);
    final wrapped = blob.sublist(16, 76);
    final dek = await aes.decrypt(
      box(wrapped),
      secretKey: await _wrappingKey(),
      aad: [...h, ...salt],
    );
    return Uint8List.fromList(
      await aes.decrypt(
        box(Uint8List.sublistView(blob, 76)),
        secretKey: SecretKey(dek),
        aad: [...h, ...salt, ...wrapped],
      ),
    );
  }

  Future<Uint8List> open(Uint8List blob) async {
    if (blob.length > 4 && blob[4] == 2) return _openEnvelope(blob);
    final h = header(blob.length - 44);
    for (int i = 0; i < 16; i++) {
      if (blob[i] != h[i]) throw FormatException();
    }
    final box = SecretBox.fromConcatenation(
      Uint8List.sublistView(blob, 16),
      nonceLength: 12,
      macLength: 16,
    );
    return Uint8List.fromList(
      await aes.decrypt(box, secretKey: await derive(), aad: [...h, ...salt]),
    );
  }
}

/// Only this library can produce an upload body. Keep plaintext and arbitrary
/// commit messages out of the GitHub client, including the background path.
final class SealedUpload {
  final String body;
  SealedUpload._(this.body);
  static Future<SealedUpload> verifiedCopy(
    Kcv codec,
    Uint8List blob, {
    bool renew = false,
  }) async {
    final data = Uint8List.fromList(blob);
    if (!renew) await codec.open(data);
    final copy = renew ? await codec.rotateDataKey(data) : data;
    return SealedUpload._(
      jsonEncode({'message': 'Copy KCV object', 'content': base64Encode(copy)}),
    );
  }

  static Future<SealedUpload> create(Kcv codec, Uint8List plain) async =>
      SealedUpload._(
        jsonEncode({
          'message': 'Add KCV object',
          'content': base64Encode(await codec.seal(plain)),
        }),
      );
}
