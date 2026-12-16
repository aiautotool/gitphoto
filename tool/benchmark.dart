import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:kct_vault/kcv.dart';

Future<void> main(List<String> paths) async {
  final inputs = <Uint8List>[];
  if (paths.isEmpty) {
    for (final n in [1024 * 1024, limit]) {
      inputs.add(Uint8List(n));
    }
  } else {
    for (final path in paths) {
      final source = File(path);
      if (await source.length() > limit) {
        throw FormatException('File >8 MiB');
      }
      inputs.add(await source.readAsBytes());
    }
  }
  for (final data in inputs) {
    final id = newId(), key = base64Url.encode(randomBytes(32));
    final timer = Stopwatch()..start();
    final blob = await Kcv(id, key).seal(data);
    timer.stop();
    final result = await Kcv(id, key).open(blob);
    if (sha256.convert(data) != sha256.convert(result)) {
      throw StateError('SHA-256 mismatch');
    }
    stdout.writeln(
      '${data.length} -> ${blob.length} bytes, ${timer.elapsedMicroseconds} us encrypt, SHA-256 OK',
    );
  }
}
