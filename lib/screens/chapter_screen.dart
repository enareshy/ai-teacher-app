import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../layout.dart';
import '../models/catalogue.dart';
import '../play/play_models.dart';
import '../play/play_screens.dart';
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
    // Chapters with a game lesson open on Play: the teacher teaches through a
    // story, short narrated videos and challenges, before the book.
    final play = PlayLibrary.has(r.chapter.id);
    final tabs = [
      if (play) const Tab(icon: Icon(Icons.sports_esports_outlined), text: 'Play'),
      const Tab(icon: Icon(Icons.menu_book_outlined), text: 'Read'),
      const Tab(icon: Icon(Icons.sticky_note_2_outlined), text: 'Notes'),
      const Tab(icon: Icon(Icons.play_circle_outline), text: 'Videos'),
      const Tab(icon: Icon(Icons.quiz_outlined), text: 'Practice'),
      const Tab(icon: Icon(Icons.school_outlined), text: 'Ask'),
    ];
    final pages = <Widget>[
      if (play) Readable(maxWidth: 900, child: PlayTab(chapterId: r.chapter.id)),
      ReadTab(chapterRef: r),
      Readable(maxWidth: 900, child: NotesTab(chapterRef: r)),
      Readable(maxWidth: 900, child: VideosTab(chapterRef: r)),
      Readable(maxWidth: 900, child: PracticeTab(chapterRef: r)),
      if (!twoPane) Readable(child: TeacherTab(chapterRef: r)),
    ];
    final count = pages.length;
    // initialTab counts from Read (0 = Read, 4 = Ask). With a Play tab first,
    // the chapter opens on Play and the other tabs move along by one.
    var initial = play
        ? (widget.initialTab == 0 ? 0 : widget.initialTab + 1)
        : kIsWeb && widget.initialTab == 0 && r.curriculum == Curriculum.ncert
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
            isScrollable: play && !twoPane && Layout.width(context) < 600,
            tabAlignment: play && !twoPane && Layout.width(context) < 600 ? TabAlignment.start : null,
            tabs: twoPane ? tabs.sublist(0, tabs.length - 1) : tabs,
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
