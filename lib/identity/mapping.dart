import 'dart:convert';
import '../catalog.dart';

const webClient =
    '435063156240-h767joajf99n7had5tjdn7499m724jmi.apps.googleusercontent.com';
String mappingSlot(int repo, String key) {
  if (repo <= 0) throw const FormatException();
  return 'identity.v2.google.${fingerprint(key, 'identity/v2/google/$repo')}';
}

class LinkedGoogleAccount {
  final String subject, email;
  LinkedGoogleAccount(this.subject, this.email) {
    if (subject.trim().isEmpty || email.trim().isEmpty) {
      throw const FormatException();
    }
  }
  static const issuer = 'https://accounts.google.com';
  factory LinkedGoogleAccount.verified(String sdkId, Map info) {
    if (info['sub'] != sdkId || info['email_verified'] != true) {
      throw StateError('Google identity mismatch');
    }
    return LinkedGoogleAccount(sdkId, info['email']);
  }
  String encode() =>
      jsonEncode({'version': 3, 'iss': issuer, 'sub': subject, 'email': email});
  factory LinkedGoogleAccount.decode(String raw) {
    final data = jsonDecode(raw);
    if (data['version'] != 2 &&
        !(data['version'] == 3 && data['iss'] == issuer)) {
      throw const FormatException();
    }
    return LinkedGoogleAccount(data['sub'], data['email']);
  }
}

class IdentityMapping {
  final Future<String?> Function() slot;
  final Future<String?> Function(String) read;
  final Future<void> Function(String, String?) write;
  IdentityMapping(this.slot, this.read, this.write);
  Future<void> replace(
    String expected,
    String? previous,
    LinkedGoogleAccount? next,
  ) async {
    if (expected != await slot() || await read(expected) != previous) {
      throw StateError('Vault changed');
    }
    await write(expected, next?.encode());
  }
}
