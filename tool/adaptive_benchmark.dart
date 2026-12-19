import 'package:kct_vault/intelligence/index.dart';
import 'package:kct_vault/tags.dart';
import 'package:kct_vault/memories/engine.dart';
import 'dart:io';

void main() {
  for (final n in [1000, 10000, 50000]) {
    final rows = List.generate(
      n,
      (i) => FrameInfo(
        '$i',
        DateTime(2020, 1, 1).add(Duration(minutes: i * 20)),
        tags: i % 100 == 90
            ? {'biển', 'cây'}
            : i % 100 == 1 || i % 10 == 0
            ? {'biển', 'bầu_trời', if (i % 30 == 10) 'nước'}
            : {'núi', 'cây'},
      ),
    );
    final timer = Stopwatch()..start();
    final match = compileQuery('nghỉ dưỡng');
    final hits = rows
        .where((f) => match(searchText('', 'image', f.date, f.tags)))
        .length;
    stdout.writeln('$n baseline $hits ${timer.elapsedMilliseconds}ms');
    timer.reset();
    final graph = PhotoGraph(rows, MemoryRules(), {}, {}, [
      (id: '0', label: 'nghỉ_dưỡng', yes: true),
    ], []);
    final build = timer.elapsedMilliseconds;
    timer.reset();
    final results = graph
        .ask('nghỉ dưỡng', {}, DateTime.now())
        .where((h) => h.id != '0')
        .toList();
    final query = timer.elapsedMilliseconds;
    final tp = results.where((h) => int.parse(h.id) % 10 == 0).length;
    stdout.writeln(
      '$n build ${build}ms query ${query}ms TP $tp FP ${results.length - tp} FN ${n ~/ 10 - 1 - tp}',
    );
  }
}
