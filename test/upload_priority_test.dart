@TestOn('vm')
library;

import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:kct_vault/device_plan.dart';
import 'package:kct_vault/upload_priority.dart';
import 'package:kct_vault/takeout_zip.dart';

void main() {
  test('small November photos precede December video and PNGs', () {
    final order = [
      UploadPriority(DateTime(2026, 12, 5), 306 * 1048576, 'movie'),
      UploadPriority(DateTime(2026, 12, 2), 1310720, 'png1'),
      UploadPriority(DateTime(2026, 12, 2), 4372562, 'png2'),
      UploadPriority(DateTime(2026, 11, 30), 51200, 'jpg'),
      UploadPriority(DateTime(2026, 11, 29), 51200, 'older'),
    ]..sort();
    expect(order.map((p) => p.id), ['jpg', 'older', 'png1', 'png2', 'movie']);
  });

  test(
    'smallest across dates, newest tie first, unknown last, stable ties',
    () {
      final day = DateTime(2026, 12, 19);
      final entries = [
        UploadPriority(day, 0, 'unknown'),
        UploadPriority(day, 300, 'large'),
        UploadPriority(day.subtract(const Duration(seconds: 1)), 1, 'old'),
        UploadPriority(day, 10, 'b'),
        UploadPriority(day, 10, 'a'),
        UploadPriority(day.add(const Duration(hours: 5)), 10, 'recent'),
      ]..sort();
      expect(entries.map((e) => e.id), [
        'old',
        'recent',
        'a',
        'b',
        'large',
        'unknown',
      ]);
    },
  );
  test('plan sorts all dates and batches before starting', () async {
    final p = DevicePlan();
    for (var i = 0; i < 15; i++) {
      final dt = DateTime(2026, 12, i == 14 ? 18 : 19);
      p.pending['$i'] = AssetEntity(
        id: '$i',
        typeInt: 1,
        width: 1,
        height: 1,
        createDateSecond: dt.millisecondsSinceEpoch ~/ 1000,
      );
    }
    int running = 0, peak = 0;
    final measured = <String>[];
    final output = <String>[];
    await for (final item in p.ordered(
      stopped: () => false,
      measure: (tag, asset) async {
        measured.add(tag);
        running++;
        if (running > peak) peak = running;
        await Future<void>.delayed(Duration.zero);
        running--;
        return 16 - int.parse(tag);
      },
    )) {
      if (output.isEmpty) expect(measured, contains('14'));
      output.add(item.tag);
    }
    expect(peak, 6);
    expect(output, [for (int i = 14; i >= 0; i--) '$i']);
  });
  test(
    'Google ZIP sorted independently of input order, including resume',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      final archive = Archive();
      for (final pair in [('large', 9), ('small', 2), ('old', 1)]) {
        final name = 'Takeout/Google Photos/album/${pair.$1}.jpg';
        archive.add(ArchiveFile.bytes(name, List.filled(pair.$2, 1)));
        archive.add(
          ArchiveFile.string(
            '$name.json',
            '{"photoTakenTime":{"timestamp":"${pair.$1 == "old" ? 1609372800 : 1609459200}"}}',
          ),
        );
      }
      final file = await File(
        '${dir.path}/test.zip',
      ).writeAsBytes(ZipEncoder().encode(archive));
      for (final skip in [0, 1]) {
        final names = <String>[];
        await readTakeout(file.path, (item, n) async {
          names.add(item.name);
        }, skip: skip);
        expect(names, ['old.jpg', 'small.jpg', 'large.jpg'].skip(skip));
      }
    },
  );
}
