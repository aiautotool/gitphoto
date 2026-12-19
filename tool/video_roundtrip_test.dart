@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:kct_vault/backup.dart';
import 'package:kct_vault/github.dart';
import 'package:kct_vault/kcv.dart';
import 'package:kct_vault/remote_library.dart';

class LocalGit extends GitHub {
  LocalGit()
    : super(
        'offline/archive',
        'test',
        MockClient((_) async => fail('unexpected network')),
      );
  final blobs = <String, Uint8List>{};
  int reads = 0;
  @override
  Future<Uint8List> download(String id) async {
    reads++;
    if (reads % 20 == 0) printOnFailure('downloaded $reads');
    return blobs[id]!;
  }
}

class Recorder extends Archive {
  Recorder(LocalGit git, String key) : super(git, key, () async => true);
  @override
  Future<void> put(String id, String path, Uint8List plain) async {
    final blobs = (git as LocalGit).blobs;
    if (!blobs.containsKey(id)) blobs[id] = await Kcv(id, key).seal(plain);
    expect(blobs[id]!.length, lessThan(500000000));
  }
}

void main() {
  test(
    'local KCV round trip for a generated MOV above 1 GiB',
    () async {
      const folder = String.fromEnvironment('KCV_VIDEO_FIXTURE');
      expect(folder, isNotEmpty);
      final root = Directory(folder), file = File('$folder/source.mov');
      final git = LocalGit(),
          archive = Recorder(git, base64Url.encode(randomBytes(32)));
      final resource = await archive.resource(file, 'one.mov', video: true);
      expect(resource['size'], greaterThan(1073741824));
      final data = {
        'v': 1,
        'created': '2026-01-01T00:00:00Z',
        'type': 'video',
        'files': [resource],
      };
      final id = await archive.manifest(data);
      final item = RemoteItem(
        id,
        await archive.decodeCatalog(id, git.blobs[id]!),
      );
      expect(item.files, hasLength(1));
      final dest = await root.createTemp('output-');
      final out = await item.fetch(archive, dest, 0);
      expect(await dest.list().length, 1);
      expect(git.reads, partCount(await file.length()));
      expect((await Process.run('cmp', [file.path, out.path])).exitCode, 0);
      expect(
        (await Process.run('ffmpeg', [
          '-v',
          'error',
          '-i',
          out.path,
          '-f',
          'null',
          '-',
        ])).exitCode,
        0,
      );
    },
    timeout: const Timeout(Duration(minutes: 15)),
  );
}
