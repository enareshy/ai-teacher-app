import 'package:material_ui/material_ui.dart';

import '../layout.dart';
import '../models/catalogue.dart';
import '../play/chapter_map.dart';
import '../theme.dart';
import 'home_screen.dart';
import 'packs_screen.dart';

class SubjectsScreen extends StatelessWidget {
  const SubjectsScreen({super.key, required this.classLevel});
  final ClassLevel classLevel;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(classLevel.label),
        actions: [
          IconButton(
            tooltip: 'Download for offline',
            icon: const Icon(Icons.download_for_offline_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const PacksScreen()),
            ),
          ),
        ],
      ),
      // Tablets show the subjects as a grid of cards; phones as a list.
      body: LayoutBuilder(
        builder: (context, box) {
          Widget tile(Subject s) => Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: t.colorScheme.primaryContainer,
                child: Icon(subjectIcon(s.name), color: t.colorScheme.primary),
              ),
              title: Text(
                s.name,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                s.books.map((b) => b.title).join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      BooksScreen(classNo: classLevel.number, subject: s),
                ),
              ),
            ),
          );
          if (box.maxWidth < 700) {
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [for (final s in classLevel.subjects) tile(s)],
            );
          }
          return Readable(
            maxWidth: 1100,
            child: GridView.extent(
              padding: const EdgeInsets.all(16),
              maxCrossAxisExtent: 520,
              mainAxisSpacing: 4,
              crossAxisSpacing: 8,
              childAspectRatio: 5,
              children: [for (final s in classLevel.subjects) tile(s)],
            ),
          );
        },
      ),
    );
  }
}

class BooksScreen extends StatelessWidget {
  const BooksScreen({super.key, required this.classNo, required this.subject});
  final int classNo;
  final Subject subject;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${subject.books.isEmpty ? 'Class' : subject.books.first.curriculum.levelWord}'
          ' $classNo · ${subject.name}',
        ),
      ),
      body: Readable(
        maxWidth: 900,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (subject.books.any((b) => b.curriculum == Curriculum.ncert && b.chapters.isNotEmpty))
              Card(
                color: const Color(0xFFE6F4EA),
                child: ListTile(
                  key: const ValueKey('open-chapter-map'),
                  leading: const Text('🗺️', style: TextStyle(fontSize: 30)),
                  title: const Text('Play the chapter map',
                      style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black87)),
                  subtitle: const Text('Beat each chapter\'s boss to open the next world.',
                      style: TextStyle(color: Colors.black54)),
                  trailing: const Icon(Icons.chevron_right, color: Colors.black54),
                  onTap: () => openChapterMap(context, classNo, subject),
                ),
              ),
            for (final b in subject.books) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(b.title, style: t.textTheme.titleMedium),
                    ),
                  ],
                ),
              ),
              if (b.isOpenStax)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                  child: Text(
                    'OpenStax open textbook · ${b.license}',
                    style: t.textTheme.bodySmall,
                  ),
                )
              else if (b.curriculum == Curriculum.us)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                  child: Text(
                    'Taught by the AI teacher: notes, practice and questions',
                    style: t.textTheme.bodySmall,
                  ),
                ),
              if (b.chapters.isEmpty)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: const Text('Chapter list coming soon'),
                    subtitle: const Text(
                      'This book will be added in an update.',
                    ),
                  ),
                ),
              for (final c in b.chapters)
                ChapterTile(
                  chapterRef: ChapterRef(
                    classNo: classNo,
                    subject: subject,
                    book: b,
                    chapter: c,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
