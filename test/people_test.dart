@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:kct_vault/kcv.dart';
import 'package:kct_vault/people_index.dart';

void main() {
  late Directory dir;
  late String key;
  late PeopleIndex index;
  FaceSample face(String id, String asset, {int revision = 2, double x = 1}) =>
      FaceSample(
        id,
        asset,
        revision,
        Uint8List.fromList(utf8.encode('private-portrait')),
        Float32List.fromList([x, 0]),
      );
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    key = base64Url.encode(randomBytes(32));
    index = PeopleIndex(dir, key);
  });
  test('local records are opaque, authenticated and recoverable', () async {
    const asset = 'private-asset';
    await index.add(asset, [face('first', asset)]);
    await index.add(asset, []);
    final group = index.create('private-label');
    index.assign('first', group);
    await index.save();
    final restored = PeopleIndex(dir, key);
    await restored.loadGroups();
    expect(await restored.loadAsset('new', previous: asset), isTrue);
    expect(await restored.loadAsset(asset), isFalse);
    expect(restored.names[group], 'private-label');
    expect(restored.links['first'], group);
    expect(restored.samples['first']!.vector.first, 1);
    final files = dir.listSync().cast<File>();
    expect(files, hasLength(2));
    for (final f in files) {
      expect(f.path, endsWith('.local'));
      final bytes = await f.readAsBytes();
      for (final marker in [
        'private-',
        base64Encode(utf8.encode('private-portrait')),
      ]) {
        expect(f.path + latin1.decode(bytes), isNot(contains(marker)));
      }
      bytes.last ^= 1;
      await f.writeAsBytes(bytes);
    }
    await expectLater(PeopleIndex(dir, key).loadGroups(), throwsA(anything));
    await expectLater(
      PeopleIndex(dir, base64Url.encode(randomBytes(32))).loadAsset('new'),
      completion(false),
    );
  });
  test(
    'manual decisions, incompatible samples, merge, split and ignore',
    () async {
      final a = face('a', 'one');
      await index.add('one', [a, face('b', 'one')]);
      await index.add('two', [
        face('c', 'two'),
        face('d', 'two', revision: 1),
        face('e', 'two', x: 0),
      ]);
      final g = index.create('group'), h = index.create('other');
      index.assign('a', g);
      expect(index.similar(a).map((f) => f.id), ['c']);
      expect(index.links.keys, ['a']);
      index.assign('c', h);
      index.merge(h, g);
      expect(index.links['c'], g);
      index.assign('c', null);
      expect(index.similar(a), isEmpty);
      await index.ignore('b');
      final restored = PeopleIndex(dir, key);
      await restored.loadGroups();
      await restored.loadAsset('one');
      await restored.loadAsset('two');
      expect(restored.samples.containsKey('b'), isFalse);
      expect(restored.similar(restored.samples['a']!), isEmpty);
      restored.removeGroup(g);
      expect(restored.links, isEmpty);
      restored.clear();
      expect(restored.samples, isEmpty);
    },
  );

  test(
    'confirmed examples rerank suggestions and exclude occupied photos',
    () async {
      final a = face('a', 'a'),
          b = face('b', 'b'),
          c = face('c', 'c'),
          d = face('d', 'd');
      b.vector.setAll(0, [0, 100]);
      d.vector.setAll(0, [0.92, 0.38]);
      for (final f in [a, b, c, d]) {
        await index.add(f.asset, [f, if (f == b) face('other', 'b')]);
      }
      final g = index.create('test');
      index.assign('a', g);
      expect(index.similar(a).first.id, 'c');
      index.assign('b', g);
      expect(index.similar(a).map((f) => f.id), ['d', 'c']);
      index.covers[g] = 'b';
      await index.save();
      final restored = PeopleIndex(dir, key);
      await restored.loadGroups();
      expect(restored.covers[g], 'b');
      final h = restored.create('second');
      restored.merge(g, h);
      expect(restored.covers[h], 'b');
      restored.assign('b', null);
      expect(restored.covers, isEmpty);
    },
  );

  test(
    'manual split persists locally and confirmation clears separation',
    () async {
      final id = index.create('person');
      index.assign('f', id);
      index.assign('f', null);
      await index.save();
      final restored = PeopleIndex(dir, key);
      await restored.loadGroups();
      expect(restored.separated, contains('f'));
      expect(restored.links, isEmpty);
      restored.assign('f', id);
      expect(restored.separated, isEmpty);
    },
  );
}
