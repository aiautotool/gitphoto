import '../smart_store.dart';
import '../catalog.dart';
import '../tags.dart';

class DotProfile {
  static const namespace = 'dot/profile/v1';
  bool paused = false, sunday = false;
  String last = '';
  final weights = <String, int>{};
  final log = <String>[];
  static Future<DotProfile> load(SmartStore store) async {
    final p = DotProfile();
    final data = await store.memo(namespace);
    if (data == null) {
      if (await store
          .file('${fingerprint(store.key, 'memo/$namespace')}.memo')
          .exists()) {
        throw const FormatException();
      }
      return p;
    }
    if (data['v'] != 1) throw const FormatException();
    p.paused = data['paused'] == true;
    p.sunday = data['sunday'] == true;
    p.last = data['last'] ?? '';
    p.weights.addAll(Map<String, int>.from(data['weights']));
    p.log.addAll(List<String>.from(data['log']));
    return p;
  }

  bool due(DateTime now) =>
      !paused && sunday && now.weekday == 7 && last != dayCode(now);
  void vote(String tag, int delta) {
    if (!paused) weights[tag] = ((weights[tag] ?? 0) + delta).clamp(-10, 10);
  }

  void clear() {
    weights.clear();
    log.clear();
    last = '';
    sunday = false;
  }

  Future<void> save(SmartStore store) => store.remember(namespace, {
    'v': 1,
    'paused': paused,
    'weights': weights,
    'log': log.take(40).toList(),
    'sunday': sunday,
    'last': last,
  });
}
