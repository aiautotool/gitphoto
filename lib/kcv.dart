import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';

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
  Kcv(String id, String key)
    : salt = parseId(id),
      recovery = SecretKey(decode(key));
  static List<int> decode(String key) {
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

  Future<Uint8List> open(Uint8List blob) async {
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
  static Future<SealedUpload> create(Kcv codec, Uint8List plain) async =>
      SealedUpload._(
        jsonEncode({
          'message': 'Add KCV object',
          'content': base64Encode(await codec.seal(plain)),
        }),
      );
}
