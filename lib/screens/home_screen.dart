import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../play/play_home_card.dart';
import '../config.dart';
import '../layout.dart';
import '../models/catalogue.dart';
import '../offline/pack_service.dart';
import '../services/app_state.dart';
import '../services/auth_service.dart';
import '../services/progress_service.dart';
import '../widgets/class_cards.dart';
import '../widgets/offline_card.dart';
import '../widgets/practice_tab.dart';
import '../theme.dart';
import 'chapter_screen.dart';
import 'consent_screens.dart';
import 'packs_screen.dart';
import 'parent_report_screen.dart';
import 'progress_screen.dart';
import 'revise_screen.dart';
import 'settings_screen.dart';
import 'subjects_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cat = context.read<Catalogue>();
    final state = context.watch<AppState>();
    final t = Theme.of(context);
    final recent = [
      for (final id in state.recent)
        if (cat.chapterById(id) != null) cat.chapterById(id)!,
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppConfig.appName),
        actions: [
          IconButton(
            tooltip: 'Download for offline',
            icon: const Icon(Icons.download_for_offline_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const PacksScreen()),
            ),
          ),
          IconButton(
            tooltip: 'My progress',
            icon: const Icon(Icons.insights_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ProgressScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Search chapters',
            icon: const Icon(Icons.search),
            onPressed: () => showSearch(
              context: context,
              delegate: ChapterSearch(cat, state.curriculum),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Profile and settings',
            icon: const ProfileAvatar(size: 32),
            onSelected: (v) async {
              final page = switch (v) {
                'profile' => const ProfileScreen(),
                'settings' => const SettingsScreen(),
                'ai' => const AiAccountsScreen(),
                'progress' => const ProgressScreen(),
                'report' => const ParentReportScreen(),
                'consent' => const ParentConsentScreen(),
                _ => null,
              };
              if (v == 'out') await context.read<AuthService>().signOut();
              if (page != null && context.mounted) {
                await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'profile',
                child: ListTile(
                  leading: const ProfileAvatar(size: 32),
                  title: Text(state.name.isEmpty ? 'Profile' : state.name),
                  subtitle: Text(context.read<AuthService>().phone ?? ''),
                ),
              ),
              const PopupMenuItem(value: 'settings', child: ListTile(leading: Icon(Icons.settings_outlined), title: Text('Settings'))),
              const PopupMenuItem(value: 'ai', child: ListTile(leading: Icon(Icons.hub_outlined), title: Text('Your AI accounts'))),
              const PopupMenuItem(value: 'progress', child: ListTile(leading: Icon(Icons.insights_outlined), title: Text('My progress by subject'))),
              const PopupMenuItem(value: 'report', child: ListTile(leading: Icon(Icons.family_restroom_outlined), title: Text('Weekly report for parents'))),
              const PopupMenuItem(value: 'consent', child: ListTile(leading: Icon(Icons.verified_user_outlined), title: Text('Parent consent'))),
              const PopupMenuItem(value: 'out', child: ListTile(leading: Icon(Icons.logout), title: Text('Sign out'))),
            ],
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          // Tablets in landscape: your day on the left, classes on the right.
          // Phones and tablets in portrait keep one column, in the usual order.
          final wide = box.maxWidth >= Layout.expanded;
          final colWidth = wide
              ? box.maxWidth / 2
              : box.maxWidth.clamp(0.0, Layout.readable);
          final classColumns = ((colWidth - 32) / 110).floor().clamp(4, 6);
          final top = <Widget>[
            Text(
              state.name.isEmpty ? 'Namaste!' : 'Namaste, ${state.name}!',
              style: t.textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            const OfflineCard(),
            const MentorCard(),
            const ReviseTodayCard(),
          ];
          final choose = <Widget>[
            const SizedBox(height: 16),
            Text('Which syllabus do you follow?', style: t.textTheme.bodyLarge),
            const SizedBox(height: 8),
            SegmentedButton<Curriculum>(
              segments: const [
                ButtonSegment(
                  value: Curriculum.ncert,
                  label: Text('India (NCERT)'),
                  icon: Icon(Icons.menu_book_outlined),
                ),
                ButtonSegment(
                  value: Curriculum.us,
                  label: Text('US STEM'),
                  icon: Icon(Icons.science_outlined),
                ),
              ],
              selected: {state.curriculum},
              onSelectionChanged: (v) => state.setCurriculum(v.first),
            ),
            const SizedBox(height: 16),
            Text(
              state.curriculum == Curriculum.us
                  ? 'Which grade are you in?'
                  : 'Which class are you in?',
              style: t.textTheme.bodyLarge,
            ),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: classColumns,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              children: [
                for (final c in cat.classesFor(state.curriculum))
                  _ClassTile(
                    number: c.number,
                    word: c.curriculum.levelWord,
                    selected: state.classNo == c.number,
                    onTap: () {
                      state.setClass(c.number);
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SubjectsScreen(classLevel: c),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ];
          final recentList = <Widget>[
            if (recent.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text('Continue learning', style: t.textTheme.titleMedium),
              const SizedBox(height: 4),
              for (final r in recent)
                ChapterTile(chapterRef: r, showBook: true),
            ],
          ];
          final extras = <Widget>[
            const SizedBox(height: 24),
            if (state.curriculum == Curriculum.ncert) const PlayHomeCard(),
            Card(
              child: ListTile(
                leading: Icon(
                  Icons.record_voice_over_outlined,
                  color: t.colorScheme.secondary,
                ),
                title: const Text('Speak the teacher\'s answers aloud'),
                trailing: Switch(
                  value: state.speakAnswers,
                  onChanged: (v) => state.setSpeakAnswers(v),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              state.curriculum == Curriculum.us
                  ? 'US STEM books are OpenStax open textbooks (Rice University), shown under '
                        'their Creative Commons licences. Grades 1 to 6 and some science topics are '
                        'taught by the AI teacher, since no open textbook covers them yet.'
                  : 'Books are NCERT\'s own textbooks, opened from ncert.nic.in.',
              style: t.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ];
          if (!wide) {
            return Readable(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [...top, ...choose, ...recentList, ...extras],
              ),
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [...top, ...recentList],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [...choose, ...extras],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Home card for the daily 5-minute revision set.
class ReviseTodayCard extends StatelessWidget {
  const ReviseTodayCard({super.key});

  @override
  Widget build(BuildContext context) {
    final progress = context.watch<ProgressService>();
    final due = progress.dueToday().length;
    final later = progress.dueLater;
    final cs = Theme.of(context).colorScheme;
    final String subtitle;
    if (due > 0) {
      subtitle =
          '$due question${due == 1 ? '' : 's'} to revise · about 5 minutes';
    } else if (later > 0) {
      subtitle =
          'All done for today. $later question${later == 1 ? '' : 's'} will come back on later days.';
    } else {
      subtitle = 'Questions you miss in Practice come back here the next day.';
    }
    return Card(
      color: due > 0 ? cs.secondaryContainer : null,
      child: ListTile(
        leading: Icon(
          Icons.replay_circle_filled_outlined,
          color: cs.secondary,
          size: 32,
        ),
        title: const Text('Revise today'),
        subtitle: Text(subtitle),
        trailing: due > 0
            ? FilledButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const ReviseScreen()),
                ),
                child: const Text('Start'),
              )
            : null,
      ),
    );
  }
}

class _ClassTile extends StatelessWidget {
  const _ClassTile({
    required this.number,
    required this.word,
    required this.selected,
    required this.onTap,
  });
  final int number;
  final String word;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: selected ? cs.primary : cs.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$number',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: selected ? cs.onPrimary : cs.primary,
              ),
            ),
            Text(
              word,
              style: TextStyle(
                fontSize: 12,
                color: selected ? cs.onPrimary : cs.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ChapterTile extends StatelessWidget {
  const ChapterTile({
    super.key,
    required this.chapterRef,
    this.showBook = false,
  });
  final ChapterRef chapterRef;
  final bool showBook;

  @override
  Widget build(BuildContext context) {
    final c = chapterRef.chapter;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: kAccent.withValues(alpha: 0.18),
          child: Text(
            '${c.no}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        title: Text(c.title),
        subtitle: showBook ? Text(chapterRef.label) : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (context.watch<PackService>().chapterSaved(c.id))
              const Padding(
                padding: EdgeInsets.only(right: 6),
                child: Tooltip(
                  message: 'Downloaded',
                  child: Icon(Icons.download_done, size: 18),
                ),
              ),
            ChapterStatusIcon(
              status: context.watch<ProgressService>().status(c.id),
              size: 20,
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ChapterScreen(chapterRef: chapterRef),
          ),
        ),
      ),
    );
  }
}

class ChapterSearch extends SearchDelegate<void> {
  ChapterSearch(this.cat, this.curriculum)
    : super(searchFieldLabel: 'Search chapters, e.g. photosynthesis');
  final Catalogue cat;
  final Curriculum curriculum;

  @override
  List<Widget>? buildActions(BuildContext context) => [
    IconButton(icon: const Icon(Icons.clear), onPressed: () => query = ''),
  ];

  @override
  Widget? buildLeading(BuildContext context) => IconButton(
    icon: const BackButtonIcon(),
    onPressed: () => close(context, null),
  );

  @override
  Widget buildResults(BuildContext context) => buildSuggestions(context);

  @override
  Widget buildSuggestions(BuildContext context) {
    final results = cat.search(query, curriculum: curriculum);
    if (results.isEmpty) {
      return Center(
        child: Text(
          query.length < 2
              ? 'Type a chapter or book name'
              : 'No chapters found',
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final r in results) ChapterTile(chapterRef: r, showBook: true),
      ],
    );
  }
}
