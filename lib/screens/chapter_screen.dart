import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/catalogue.dart';
import '../services/app_state.dart';
import '../widgets/class_cards.dart';
import '../widgets/notes_tab.dart';
import '../widgets/practice_tab.dart';
import '../widgets/read_tab.dart';
import '../widgets/teacher_tab.dart';
import '../widgets/videos_tab.dart';

class ChapterScreen extends StatefulWidget {
  const ChapterScreen({super.key, required this.chapterRef, this.initialTab = 0});
  final ChapterRef chapterRef;
  final int initialTab;

  @override
  State<ChapterScreen> createState() => _ChapterScreenState();
}

class _ChapterScreenState extends State<ChapterScreen> {
  @override
  void initState() {
    super.initState();
    context.read<AppState>().openedChapter(widget.chapterRef.chapter.id);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.chapterRef;
    return DefaultTabController(
      length: 5,
      // The web version can't show NCERT's PDF inside the page, so it opens on Notes.
      initialIndex: kIsWeb && widget.initialTab == 0 && r.curriculum == Curriculum.ncert
          ? 1
          : widget.initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${r.chapter.no}. ${r.chapter.title}',
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(r.label,
                  style: Theme.of(context).textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Start class',
              icon: const Icon(Icons.co_present_outlined),
              onPressed: () => openClass(context, r),
            ),
          ],
          bottom: const TabBar(
            isScrollable: false,
            tabs: [
              Tab(icon: Icon(Icons.menu_book_outlined), text: 'Read'),
              Tab(icon: Icon(Icons.sticky_note_2_outlined), text: 'Notes'),
              Tab(icon: Icon(Icons.play_circle_outline), text: 'Videos'),
              Tab(icon: Icon(Icons.quiz_outlined), text: 'Practice'),
              Tab(icon: Icon(Icons.school_outlined), text: 'Ask'),
            ],
          ),
        ),
        body: TabBarView(
          physics: const NeverScrollableScrollPhysics(),
          children: [
            ReadTab(chapterRef: r),
            NotesTab(chapterRef: r),
            VideosTab(chapterRef: r),
            PracticeTab(chapterRef: r),
            TeacherTab(chapterRef: r),
          ],
        ),
      ),
    );
  }
}
