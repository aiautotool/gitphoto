import 'dart:convert';
import 'dart:typed_data';
import '../kcv.dart';
import '../catalog.dart';

String memoryPath(String id) =>
    '/contents/.kcv/memories/${id.substring(0, 2)}/$id.kcv';
String memoryKey(String key, String id) => fingerprint(key, 'memories/v1/$id');
String revision(String key, Map data) =>
    fingerprint(key, 'memories/revision/${jsonEncode(data)}');

Future<Map> decodeRevision(
  String key,
  String id,
  String sha,
  Uint8List blob,
) async {
  if (gitBlobSha(blob) != sha) throw const FormatException();
  final data =
      jsonDecode(utf8.decode(await Kcv(memoryKey(key, id), key).open(blob)))
          as Map;
  if (data['v'] != 1 || revision(key, data) != id) {
    throw const FormatException();
  }
  return data;
}
