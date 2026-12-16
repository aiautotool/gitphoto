import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'kcv.dart';

/// KCVK v1: magic/version | salt | nonce | encrypted repo ID + key | tag.
class KeyFile {
  static const magic = [75, 67, 86, 75, 1];
  static const length = 5 + 16 + 12 + 40 + 16;
  static Future<SecretKey> _derive(String password, List<int> salt) => Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 600000,
    bits: 256,
  ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
  static Future<Uint8List> wrap(int repo, String key, String password) async {
    if (repo <= 0 || password.trim().runes.length < 12) {
      throw const FormatException();
    }
    final header = Uint8List.fromList([...magic, ...randomBytes(16)]);
    final data = Uint8List(40)..setAll(8, Kcv.decode(key));
    ByteData.sublistView(data).setInt64(0, repo);
    try {
      final box = await AesGcm.with256bits().encrypt(
        data,
        secretKey: await _derive(password, header.sublist(5)),
        nonce: randomBytes(12),
        aad: header,
      );
      return Uint8List.fromList([...header, ...box.concatenation()]);
    } finally {
      data.fillRange(0, data.length, 0);
    }
  }

  static Future<String> unwrap(
    Uint8List input,
    int repo,
    String password,
  ) async {
    if (input.length != length || repo <= 0) throw const FormatException();
    for (int i = 0; i < magic.length; i++) {
      if (input[i] != magic[i]) throw const FormatException();
    }
    final header = input.sublist(0, 21);
    final box = SecretBox.fromConcatenation(
      input.sublist(21),
      nonceLength: 12,
      macLength: 16,
    );
    final data = Uint8List.fromList(
      await AesGcm.with256bits().decrypt(
        box,
        secretKey: await _derive(password, header.sublist(5)),
        aad: header,
      ),
    );
    try {
      if (ByteData.sublistView(data).getInt64(0) != repo) {
        throw const WrongVault();
      }
      return base64Url.encode(data.sublist(8));
    } finally {
      data.fillRange(0, data.length, 0);
    }
  }
}

class WrongVault implements Exception {
  const WrongVault();
}
