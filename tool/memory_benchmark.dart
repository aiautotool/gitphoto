import 'dart:io';
import 'package:kct_vault/memories/engine.dart';

void main() {
  for (final size in [1000, 10000, 50000]) {
    final photos = List.generate(
      size,
      (i) => FrameInfo(
        '$i',
        DateTime(2018, 1, 1).add(Duration(minutes: 45 * i)),
        tags: {'biển'},
        quality: i % 100,
        hash: (i + 1) * 39483732971,
      ),
    );
    final watch = Stopwatch()..start();
    final stories = compose(photos, DateTime(2026, 12, 19), MemoryRules());
    watch.stop();
    stdout.writeln(
      '$size | ${stories.length} | ${watch.elapsedMilliseconds} ms',
    );
  }
}
