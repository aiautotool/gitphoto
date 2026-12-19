import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../backup.dart';
import '../github.dart';
import '../kcv.dart';
import '../memories/envelope.dart';

final _path = RegExp(
  r'^(objects|\.kcv/(?:catalog|previews|records|memories))/([0-9a-f]{2})/([0-9a-f]{32})\.kcv$',
);
String objectId(String key, String path) {
  final m = _path.firstMatch(path);
  if (m == null || !m[3]!.startsWith(m[2]!)) throw const FormatException();
  final id = m[3]!;
  return switch (m[1]) {
    '.kcv/previews' => fingerprint(key, 'preview/$id'),
    '.kcv/records' => recordKey(key, id),
    '.kcv/memories' => memoryKey(key, id),
    _ => id,
  };
}

class RepositoryMigration {
  final Archive source;
  final GitHub target;
  final Future<String?> Function() read;
  final Future<void> Function(String) save;
  final bool renew;
  RepositoryMigration(
    this.source,
    this.target,
    this.read,
    this.save, {
    this.renew = false,
  });
  Future<void> run(void Function(int, int) progress) async {
    await source.verifyRoot();
    await target.check(true);
    if (target.identity == null || target.identity == source.git.identity) {
      throw const FormatException();
    }
    final key = source.key;
    final snapshot = await source.git.tree();
    final paths =
        snapshot.keys
            .where((p) => p.startsWith('objects/') || p.startsWith('.kcv/'))
            .toList()
          ..sort();
    if (!paths.remove('.kcv/root.kcv')) throw const FormatException();
    for (final p in paths) {
      objectId(key, p);
    }
    final digest = sha256
        .convert(
          utf8.encode(
            jsonEncode([
              source.git.identity,
              target.identity,
              renew,
              snapshot['.kcv/root.kcv'],
              for (final p in paths) [p, snapshot[p]],
            ]),
          ),
        )
        .toString();
    final prior = await read();
    final checkpoint = prior == null ? null : jsonDecode(prior);
    if (checkpoint != null && checkpoint['snapshot'] != digest) {
      throw StateError('Source changed');
    }
    Map<String, String> dest;
    try {
      dest = await target.tree();
    } on GitFailure catch (e) {
      if (e.status != 409) rethrow;
      dest = {};
    }
    if (checkpoint == null &&
        dest.keys.any(
          (p) => p.startsWith('objects/') || p.startsWith('.kcv/'),
        )) {
      throw StateError('Target not empty');
    }
    if (checkpoint == null) {
      await save(jsonEncode({'snapshot': digest, 'done': 0}));
    }
    final destination = Archive(target, key, source.active);
    final expected = <String, String>{};
    final allowed = paths.toSet()..add('.kcv/root.kcv');
    if (dest.keys.any(
      (p) =>
          (p.startsWith('objects/') || p.startsWith('.kcv/')) &&
          !allowed.contains(p),
    )) {
      throw StateError('Foreign files');
    }
    var done = 0;
    for (final p in paths) {
      await source.guard();
      final path = '/contents/$p';
      final codec = Kcv(objectId(key, p), key);
      final input = await source.git.request(path);
      if (gitBlobSha(input) != snapshot[p]) throw StateError('Source changed');
      final plain = await codec.open(input);
      if (p.startsWith('.kcv/catalog/')) {
        final manifest = await decodeManifest(key, objectId(key, p), input);
        for (final file in manifest['files']) {
          for (final id in file['parts']) {
            if (!snapshot.containsKey(source.git.path(id).substring(10))) {
              throw StateError('Missing part');
            }
          }
        }
      }
      if (!dest.containsKey(p)) {
        await source.guard();
        await target.request(
          path,
          sealed: await SealedUpload.verifiedCopy(codec, input, renew: renew),
        );
      }
      final copied = await target.request(path);
      if (!renew && sha256.convert(copied) != sha256.convert(input)) {
        throw StateError('Checksum');
      }
      if (sha256.convert(await codec.open(copied)) != sha256.convert(plain)) {
        throw StateError('Contents');
      }
      if (renew &&
          (copied[4] != 2 || sha256.convert(input) == sha256.convert(copied))) {
        throw StateError('Rotation');
      }
      expected[p] = gitBlobSha(copied);
      await save(jsonEncode({'snapshot': digest, 'done': ++done}));
      progress(done, paths.length);
    }
    await source.guard();
    final latest = await source.git.tree(),
        current = await target.tree().catchError((Object e) {
          if (e is GitFailure && e.status == 409 && paths.isEmpty) {
            return <String, String>{};
          }
          throw e;
        });
    if (allowed.any((p) => latest[p] != snapshot[p]) ||
        latest.keys.any(
          (p) =>
              (p.startsWith('objects/') || p.startsWith('.kcv/')) &&
              !allowed.contains(p),
        ) ||
        current.keys.any(
          (p) =>
              (p.startsWith('objects/') || p.startsWith('.kcv/')) &&
              !allowed.contains(p),
        ) ||
        expected.keys.any((p) => current[p] != expected[p])) {
      throw StateError('Snapshot changed');
    }
    await source.guard();
    await destination.verifyRoot(create: true);
    await destination.verifyRoot();
    await save(
      jsonEncode({'snapshot': digest, 'done': done, 'verified': true}),
    );
  }
}
