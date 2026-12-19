import 'package:flutter/foundation.dart';
import 'dart:io';
import 'package:flutter/services.dart';
import '../catalog.dart';
import 'library.dart';
import 'engine.dart';

final renderProgress = ValueNotifier<double?>(null);
const memoryChannel = MethodChannel('kcv/memories');
String tokenForStory(MemoryLibrary m, Story s) =>
    fingerprint(m.store.key, 'reminder/${s.id}');
DateTime nextTime(DateTime now, int hour) {
  if (hour < 9 || hour >= 20) throw ArgumentError.value(hour);
  final d = DateTime(now.year, now.month, now.day, hour);
  return d.isAfter(now) ? d : DateTime(now.year, now.month, now.day + 1, hour);
}

// Serialize native cancellation and replacement across rapid preference edits.
Future<void> _pending = Future.value();
Future<void> scheduleMemory(MemoryLibrary m) {
  if (!Platform.isIOS || m.closed) return Future.value();
  final next = _pending.then((_) => _replace(m));
  _pending = next.catchError((Object _) {});
  return next;
}

Future<void> _replace(MemoryLibrary m) async {
  if (m.closed) return;
  if (!m.enabled || m.reminderChoice == false) {
    await memoryChannel.invokeMethod('cancel');
    m.nextReminder = null;
    m.refresh();
    return;
  }
  if (m.running) return;
  final status = await memoryChannel.invokeMethod<String>('status');
  if (m.closed || !m.enabled || m.reminderChoice == false) return;
  final allowed =
      status == 'allowed' ||
      (status == 'new' &&
          await memoryChannel.invokeMethod<bool>('permission') == true);
  if (m.closed || !m.enabled || m.reminderChoice == false) return;
  if (m.notify != allowed) {
    m.notify = allowed;
    await m.persist();
    m.refresh();
  }
  if (!allowed || m.closed || m.running) return;
  await memoryChannel.invokeMethod('cancel', false);
  final now = DateTime.now(), first = nextTime(DateTime.now(), m.hour);
  final log = await m.db.getRecord('reminders') ?? {};
  final history = Map<String, int>.from(log['sent'] ?? {});
  history.removeWhere(
    (k, v) =>
        v > now.millisecondsSinceEpoch ||
        now.difference(DateTime.fromMillisecondsSinceEpoch(v)).inDays > 7,
  );
  final used = history.keys.toSet();
  final usedDates = history.values
      .map((v) => dateKey(DateTime.fromMillisecondsSinceEpoch(v)))
      .toSet();
  final future = <String, String>{};
  final input = m.frames.values.toList();
  for (int i = 0; i < 7; i++) {
    if (!m.enabled || !m.notify || m.closed || m.running) return;
    final date = DateTime(first.year, first.month, first.day + i, m.hour);
    final key = dateKey(date);
    if (usedDates.contains(key) ||
        history.values
                .where(
                  (v) =>
                      date
                          .difference(DateTime.fromMillisecondsSinceEpoch(v))
                          .inHours <
                      168,
                )
                .length >=
            3) {
      continue;
    }
    final anniversaries = compose(
      input
          .where((f) => f.date.month == date.month && f.date.day == date.day)
          .toList(),
      date,
      m.rules,
    ).where((s) => s.kind == 'day' && !m.saved.containsKey(s.id));
    final options = [
      ...anniversaries,
      ...m.stories.where((s) => s.kind != 'day' && s.kind != 'week'),
    ];
    final choice = options
        .where(
          (s) => !m.seen.contains(s.id) && !used.contains(tokenForStory(m, s)),
        )
        .firstOrNull;
    if (choice == null) continue;
    final token = tokenForStory(m, choice);
    final ok = await memoryChannel.invokeMethod<bool>('schedule', {
      'slot': i,
      'year': date.year,
      'month': date.month,
      'day': date.day,
      'hour': date.hour,
      'token': token,
    });
    if (ok == true) {
      history[token] = date.millisecondsSinceEpoch;
      used.add(token);
      future[key] = choice.id;
    }
  }
  if (!m.closed) {
    await m.db.save('reminders', {'sent': history, 'plan': future});
    final ms = await memoryChannel.invokeMethod<int>('next');
    m.nextReminder = ms == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(ms);
    m.refresh();
  }
}
