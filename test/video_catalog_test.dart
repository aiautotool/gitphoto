@TestOn('vm')
library;

import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/catalog.dart';
import 'package:kct_vault/kcv.dart';
import 'package:kct_vault/remote_library.dart';

void main() {
  test(
    'one original, catalog entry and preview for a multipart video',
    () async {
      final key = base64Url.encode(randomBytes(32));
      const length = 1500000123;
      final parts = List.generate(partCount(length), (_) => newId());
      final data = bytes(
        jsonEncode({
          'v': 1,
          'created': '2026-01-01T00:00:00Z',
          'type': 'video',
          'files': [
            {'name': 'private-video.mov', 'size': length, 'parts': parts},
          ],
        }),
      );
      final id = fingerprint(key, 'manifest/${sha256.convert(data)}');
      final blob = await Kcv(id, key).seal(data);
      expect(latin1.decode(blob), isNot(contains('private-video.mov')));
      final tree = {
        catalogPath(id).substring(10): 'metadata',
        previewPath(id).substring(10): 'thumb',
        for (final part in parts)
          'objects/${part.substring(0, 2)}/$part.kcv': 'part',
      };
      expect(catalogIds(tree), [id]);
      final item = RemoteItem(id, await decodeManifest(key, id, blob));
      expect(item.type, 'video');
      expect(item.size, length);
      expect(item.files, hasLength(1));
      expect(item.files.single['parts'], parts);
      expect(tree[previewPath(item.id).substring(10)], 'thumb');
    },
  );
}
