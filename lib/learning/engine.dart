/// One instance per vault. Only explicit favorites provide feedback.
class LearningEngine {
  bool enabled = true;
  final _kinds = <String, int>{};
  final _topics = <String, String>{};
  final _counts = <String, int>{};
  final _ignored = <String>{};
  final _likes = <String>{};
  Set<String> get likes => Set.unmodifiable(_likes);
  LearningEngine();
  LearningEngine.restore(Map data) {
    enabled = data['personalize'] != false;
    _likes.addAll(List<String>.from(data['likes'] ?? []));
    _ignored.addAll(List<String>.from(data['unweightedLikes'] ?? []));
    _kinds.addAll(Map<String, int>.from(data['weights'] ?? {}));
    for (final e in Map<String, String>.from(
      data['likedTopics'] ?? {},
    ).entries) {
      if (_likes.contains(e.key)) _record(e.key, e.value);
    }
  }
  void _record(String id, String topic) {
    _topics[id] = topic;
    _counts[topic] = (_counts[topic] ?? 0) + 1;
  }

  void toggle(String id, String kind, Iterable<Set<String>> labels) {
    final add = _likes.add(id);
    if (!add) {
      _likes.remove(id);
      if (_ignored.remove(id)) return;
      final old = _topics.remove(id);
      if (old != null) {
        final n = _counts[old]! - 1;
        if (n == 0) {
          _counts.remove(old);
        } else {
          _counts[old] = n;
        }
      }
    } else if (!enabled) {
      _ignored.add(id);
      return;
    } else {
      final counts = <String, int>{};
      var n = 0;
      for (final tags in labels) {
        n++;
        for (final tag in tags) {
          counts[tag] = (counts[tag] ?? 0) + 1;
        }
      }
      final topic = counts.entries
          .where((e) => e.value * 2 > n)
          .firstOrNull
          ?.key;
      if (topic != null) _record(id, topic);
    }
    final count = (_kinds[kind] ?? 0) + (add ? 1 : -1);
    if (count <= 0) {
      _kinds.remove(kind);
    } else {
      _kinds[kind] = count;
    }
  }

  int bonus(String kind, String? topic) => enabled
      ? (_kinds[kind] ?? 0).clamp(0, 10) * 10 +
            (_counts[topic] ?? 0).clamp(0, 5) * 5
      : 0;
  void reset() {
    _ignored.addAll(_likes);
    _topics.clear();
    _counts.clear();
    _kinds.clear();
  }

  Map<String, dynamic> encode() => {
    'unweightedLikes': _ignored.toList(),
    'likes': _likes.toList(),
    'weights': Map.of(_kinds),
    'likedTopics': Map.of(_topics),
    'personalize': enabled,
  };
}
