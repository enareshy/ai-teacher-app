import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/catalogue.dart';
import '../screens/chapter_screen.dart';
import 'play_models.dart';

/// Home card that opens the chapters taught as games.
class PlayHomeCard extends StatelessWidget {
  const PlayHomeCard({super.key});

  static const _looks = {
    '10-jemh1-1': ('🔐', 'Maths: The Prime Code'),
    '10-jesc1-1': ('🧪', 'Science: Kitchen Lab Detective'),
    '10-jess2-1': ('🏛️', 'Economics: Mission Development'),
  };

  @override
  Widget build(BuildContext context) {
    Catalogue? cat;
    try {
      cat = context.read<Catalogue>();
    } catch (_) {}
    if (cat == null) return const SizedBox.shrink();
    final refs = [for (final id in PlayLibrary.ids) if (cat.chapterById(id) != null) cat.chapterById(id)!];
    if (refs.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Text('🎮', style: TextStyle(fontSize: 26)),
            const SizedBox(width: 8),
            Expanded(child: Text('Learn by playing', style: t.textTheme.titleMedium)),
            Text('New', style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.secondary)),
          ]),
          const SizedBox(height: 4),
          Text('Class 10 chapters taught as a game: watch your teacher\'s short video, then win each level.',
              style: t.textTheme.bodySmall),
          const SizedBox(height: 8),
          for (final r in refs)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Text(_looks[r.chapter.id]?.$1 ?? '🎮', style: const TextStyle(fontSize: 28)),
              title: Text(_looks[r.chapter.id]?.$2 ?? r.chapter.title),
              subtitle: Text('Class ${r.classNo} · ${r.chapter.title}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => ChapterScreen(chapterRef: r))),
            ),
        ]),
      ),
    );
  }
}
