import 'dart:io';
import 'package:kct_vault/tags.dart';

void main() {
  final index = List.generate(
    10000,
    (i) => searchText(
      'IMG_$i.jpg',
      i % 7 == 0 ? 'video' : 'image',
      DateTime(2023 + i % 4),
      [if (i.isEven) 'biển', if (i % 3 == 0) 'chó', if (i % 5 == 0) 'cà_phê'],
    ),
  );
  const queries = [
    '#biển 2025',
    'coffee -video',
    'chó | mèo',
    'IMG_128',
    'ảnh cà phê',
    'beach 2024',
  ];
  final durations = <int>[];
  var hits = 0;
  for (int i = 0; i < 110; i++) {
    final timer = Stopwatch()..start();
    final match = compileQuery(queries[i % queries.length]);
    hits += index.where(match).length;
    timer.stop();
    if (i >= 10) durations.add(timer.elapsedMicroseconds);
  }
  durations.sort();
  stdout.writeln(
    '10,000 synthetic records, warm index, 100 searches, p95 ${durations[94] / 1000} ms, checksum $hits',
  );
}
