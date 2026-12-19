import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'kcv.dart';

const maxUploadBytes = 1000000000;
// Older releases accepted files up to 1 GiB. Keep them readable.
const maxRestoreBytes = 1024 * 1024 * 1024;
// V1 stores each 32-character part ID as 35 bytes in its JSON array.
// Leave room for the file name, dates, and an optional paired photo.
const maxVideoParts = (limit - 65536) ~/ 35;
const maxVideoBytes = maxVideoParts * limit;
bool exceedsUploadLimit(int bytes, {bool video = false}) =>
    bytes > (video ? maxVideoBytes : maxUploadBytes);

int partCount(int size) {
  if (size <= 0 || size > maxVideoBytes) throw const FormatException();
  return 1 + (size - 1) ~/ limit;
}

int partSize(int size, int index) {
  final count = partCount(size);
  if (index < 0 || index >= count) {
    throw RangeError.index(index, null, 'index', null, count);
  }
  return index == count - 1 ? size - index * limit : limit;
}

const rootId = '00000000000000000000000000000000';
const rootPath = '/contents/.kcv/root.kcv';
Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s));
String fingerprint(String key, String label) {
  final sub = Hmac(sha256, Kcv.decode(key)).convert(bytes('kcv/v1/dedup'));
  return Hmac(
    sha256,
    sub.bytes,
  ).convert(bytes(label)).toString().substring(0, 32);
}

List<String> catalogIds(Map<String, String> tree) {
  final pattern = RegExp(r'^\.kcv/catalog/([a-f0-9]{2})/([a-f0-9]{32})\.kcv$');
  return [
    for (final path in tree.keys)
      if (pattern.firstMatch(path) case final RegExpMatch m)
        if (m[2]!.startsWith(m[1]!)) m[2]!,
  ];
}

String previewPath(String id) =>
    '/contents/.kcv/previews/${id.substring(0, 2)}/$id.kcv';

String gitBlobSha(Uint8List blob) {
  final buffer = BytesBuilder(copy: false)
    ..add(utf8.encode('blob ${blob.length}\x00'))
    ..add(blob);
  return sha1.convert(buffer.takeBytes()).toString();
}

String catalogPath(String id) =>
    '/contents/.kcv/catalog/${id.substring(0, 2)}/$id.kcv';

Future<Map> decodeManifest(String key, String id, Uint8List blob) async {
  final data = await Kcv(id, key).open(blob);
  if (fingerprint(key, 'manifest/${sha256.convert(data)}') != id) {
    throw FormatException();
  }
  final m = jsonDecode(utf8.decode(data));
  if (m['v'] != 1 ||
      !['image', 'video', 'live'].contains(m['type']) ||
      m['files'].length != (m['type'] == 'live' ? 2 : 1)) {
    throw FormatException();
  }
  return m;
}

String recordPath(String id) {
  parseId(id);
  return '/contents/.kcv/records/${id.substring(0, 2)}/$id.kcv';
}

String recordKey(String key, String id) => fingerprint(key, 'metadata/v1/$id');

/// Authenticated whitespace padding hides exact tag and rule lengths. JSON
/// decoders accept trailing spaces, so v1 readers need no special handling.
Uint8List recordBytes(Map record) {
  final plain = bytes(jsonEncode(record));
  final result = Uint8List(((plain.length + 1023) ~/ 1024) * 1024);
  result.setAll(0, plain);
  result.fillRange(plain.length, result.length, 32);
  return result;
}
