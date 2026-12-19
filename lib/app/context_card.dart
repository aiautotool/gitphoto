import 'package:flutter/material.dart';
import '../memories/engine.dart';
import '../memories/library.dart';
import '../memories/screen.dart';
import '../sync.dart';

Story? highlight(List<Story> stories, Set<String> seen, Set<String> likes) {
  Story? best;
  int score = -1;
  for (final s in stories) {
    if (seen.contains(s.id)) continue;
    final rank =
        switch (s.kind) {
          'day' => 40,
          'soon' => 30,
          'trip' => 20,
          'echo' => 10,
          _ => 0,
        } +
        (likes.contains(s.id) ? 10 : 0);
    if (rank > 0 && rank > score) {
      best = s;
      score = rank;
    }
  }
  return best;
}

class ContextCard extends StatelessWidget {
  final ValueNotifier<MemoryLibrary?> memory;
  final VoidCallback backup;
  const ContextCard({super.key, required this.memory, required this.backup});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: progress,
    builder: (_, state, child) {
      if (failedTags.isNotEmpty) {
        return ListTile(
          leading: Icon(
            Icons.cloud_off_outlined,
            color: Theme.of(context).colorScheme.error,
          ),
          title: Text('${failedTags.length} mục cần kiểm tra'),
          onTap: backup,
          trailing: const Icon(Icons.chevron_right),
        );
      }
      return child!;
    },
    child: ValueListenableBuilder(
      valueListenable: memory,
      builder: (_, m, _) {
        if (m == null) return const SizedBox.shrink();
        return ListenableBuilder(
          listenable: m,
          builder: (_, _) {
            if (!m.ready ||
                !m.enabled ||
                m.running ||
                !m.showShelf ||
                m.closed) {
              return const SizedBox.shrink();
            }
            final s = highlight(m.stories, m.seen, m.likes);
            if (s == null) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
              child: SizedBox(height: 104, child: MemoryCard(m, s, backup)),
            );
          },
        );
      },
    ),
  );
}
