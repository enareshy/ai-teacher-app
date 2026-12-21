import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../layout.dart';
import '../models/catalogue.dart';
import '../services/app_state.dart';
import '../widgets/class_cards.dart';
import '../widgets/notes_tab.dart';
import '../widgets/practice_tab.dart';
import '../widgets/read_tab.dart';
import '../widgets/study_clock.dart';
import '../widgets/teacher_tab.dart';
import '../widgets/videos_tab.dart';

class ChapterScreen extends StatefulWidget {
  const ChapterScreen({
    super.key,
    required this.chapterRef,
    this.initialTab = 0,
  });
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
    // On a wide tablet screen the AI teacher sits beside the chapter, so a
    // student can read and ask at the same time. Phones keep five tabs.
    final twoPane = Layout.width(context) >= Layout.twoPane;
    const tabs = [
      Tab(icon: Icon(Icons.menu_book_outlined), text: 'Read'),
      Tab(icon: Icon(Icons.sticky_note_2_outlined), text: 'Notes'),
      Tab(icon: Icon(Icons.play_circle_outline), text: 'Videos'),
      Tab(icon: Icon(Icons.quiz_outlined), text: 'Practice'),
      Tab(icon: Icon(Icons.school_outlined), text: 'Ask'),
    ];
    final pages = <Widget>[
      ReadTab(chapterRef: r),
      Readable(maxWidth: 900, child: NotesTab(chapterRef: r)),
      Readable(maxWidth: 900, child: VideosTab(chapterRef: r)),
      Readable(maxWidth: 900, child: PracticeTab(chapterRef: r)),
      if (!twoPane) Readable(child: TeacherTab(chapterRef: r)),
    ];
    final count = pages.length;
    var initial =
        kIsWeb && widget.initialTab == 0 && r.curriculum == Curriculum.ncert
        // The web version can't show NCERT's PDF inside the page, so it opens on Notes.
        ? 1
        : widget.initialTab;
    if (initial >= count) initial = 0; // Ask is always open beside the chapter
    final tabView = TabBarView(
      physics: const NeverScrollableScrollPhysics(),
      children: pages,
    );
    return StudyClock(
      chapterId: r.chapter.id,
      child: DefaultTabController(
      length: count,
      initialIndex: initial,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${r.chapter.no}. ${r.chapter.title}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                r.label,
                style: Theme.of(context).textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Start class',
              icon: const Icon(Icons.co_present_outlined),
              onPressed: () => openClass(context, r),
            ),
          ],
          bottom: TabBar(
            isScrollable: false,
            tabs: twoPane ? tabs.sublist(0, 4) : tabs,
          ),
        ),
        body: twoPane
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: tabView),
                  const VerticalDivider(width: 1),
                  SizedBox(
                    width: (Layout.width(context) * 0.36).clamp(360.0, 460.0),
                    child: TeacherTab(chapterRef: r),
                  ),
                ],
              )
            : tabView,
      ),
    ),
    );
  }
}
