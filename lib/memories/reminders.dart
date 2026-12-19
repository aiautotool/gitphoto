import 'dart:io';
import 'package:flutter/services.dart';
import '../catalog.dart';
import 'library.dart';
import 'engine.dart';

const memoryChannel = MethodChannel('kcv/memories');
String tokenForStory(MemoryLibrary m, Story s) =>
    fingerprint(m.store.key, 'reminder/${s.id}');
DateTime nextTime(DateTime now, int hour) {
  if (hour < 9 || hour >= 20) throw ArgumentError.value(hour);
  final d = DateTime(now.year, now.month, now.day, hour);
  return d.isAfter(now) ? d : DateTime(now.year, now.month, now.day + 1, hour);
}

Future<void> scheduleMemory(MemoryLibrary m) async {
  if (!Platform.isIOS || m.closed) return;
  await memoryChannel.invokeMethod('cancel');
  if (!m.enabled || !m.notify || m.stories.isEmpty || m.closed) return;
  final now = DateTime.now(), when = nextTime(DateTime.now(), m.hour);
  final log = await m.db.getRecord('reminders') ?? {};
  final history = Map<String, String>.from(log['dates'] ?? {});
  final day = dateKey(when);
  history.removeWhere((k, v) => when.difference(DateTime.parse(k)).inDays >= 7);
  if (history.length >= 3 && !history.containsKey(day)) return;
  final eligible = m.stories.where(
    (s) =>
        !m.seen.contains(s.id) &&
        (s.kind != 'day' || dateKey(now) == day) &&
        !history.entries.any(
          (e) => e.key != day && e.value == tokenForStory(m, s),
        ),
  );
  if (eligible.isEmpty || m.closed) return;
  final token = tokenForStory(m, eligible.first);
  if (!m.enabled ||
      !m.notify ||
      !m.stories.any((s) => tokenForStory(m, s) == token)) {
    return;
  }
  final ok = await memoryChannel.invokeMethod<bool>('schedule', {
    'year': when.year,
    'month': when.month,
    'day': when.day,
    'hour': when.hour,
    'token': token,
  });
  if (ok == true && !m.closed) {
    history[day] = token;
    await m.db.save('reminders', {'dates': history});
  }
}
