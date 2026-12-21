import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/catalogue.dart';
import '../screens/chapter_screen.dart';
import '../screens/badges_screen.dart';
import '../screens/class_screen.dart';
import '../services/app_state.dart';
import '../services/progress_service.dart';
import '../services/rewards_service.dart';
import 'teacher_avatar.dart';
import 'study_clock.dart';

void openClass(BuildContext context, ChapterRef r) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => StudyClock(chapterId: r.chapter.id, child: ClassScreen(chapterRef: r))));

/// Invites the student to take the chapter's guided class.
class StartClassCard extends StatelessWidget {
  const StartClassCard({super.key, required this.chapterRef});
  final ChapterRef chapterRef;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final done = context.watch<RewardsService>().finishedClass(chapterRef.chapter.id);
    return Card(
      color: t.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          const TeacherAvatar(size: 56),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(done ? 'Take the class again' : 'Take a class with your teacher',
                  style: t.textTheme.titleMedium),
              Text('Short steps, a quick question after each one, time for doubts, a recap and homework.',
                  style: t.textTheme.bodySmall),
              const SizedBox(height: 8),
              FilledButton.icon(
                icon: const Icon(Icons.co_present_outlined),
                label: const Text('Start class'),
                onPressed: () => openClass(context, chapterRef),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// The mentor on Home: the day's plan, the streak and stars, the next class
/// and a weak topic to practise.
class MentorCard extends StatelessWidget {
  const MentorCard({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cat = context.read<Catalogue>();
    final state = context.watch<AppState>();
    final rewards = context.watch<RewardsService>();
    final progress = context.watch<ProgressService>();

    ChapterRef? nextClass;
    for (final id in state.recent) {
      final r = cat.chapterById(id);
      if (r != null && !rewards.finishedClass(id)) {
        nextClass = r;
        break;
      }
    }
    final weakId = progress.lastWeakChapter;
    final weakRef = weakId == null ? null : cat.chapterById(weakId);
    final weakTopic = weakId == null ? null : progress.weakTopics(weakId).firstOrNull;
    final streak = rewards.streak;
    // A brand-new student has no plan yet; the class picker comes first.
    if (state.recent.isEmpty && rewards.stars == 0 && weakRef == null) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const TeacherAvatar(size: 40),
            const SizedBox(width: 10),
            Expanded(child: Text('Your plan for today', style: t.textTheme.titleMedium)),
            const Icon(Icons.local_fire_department, color: Colors.deepOrange, size: 20),
            Text(' $streak', semanticsLabel: '$streak day streak'),
            const SizedBox(width: 10),
            const Icon(Icons.star_rounded, color: Colors.amber, size: 20),
            Text(' ${rewards.stars}', semanticsLabel: '${rewards.stars} stars'),
          ]),
          const SizedBox(height: 8),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BadgesScreen())),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                DailyGoalRing(today: rewards.starsToday, goal: RewardsService.dailyGoal),
                const SizedBox(width: 12),
                Expanded(child: LevelCard(stars: rewards.stars, compact: true)),
                const SizedBox(width: 8),
                Tooltip(
                  message: 'My stars and badges',
                  child: Badge.count(
                    count: rewards.badges.length,
                    isLabelVisible: rewards.badges.isNotEmpty,
                    child: const Icon(Icons.military_tech, color: Colors.amber, size: 28),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            rewards.learnedToday
                ? 'You have studied today. Well done!'
                : streak > 0
                    ? 'Study today to keep your $streak-day streak.'
                    : 'Study a little every day to build a streak.',
            style: t.textTheme.bodySmall,
          ),
          if (nextClass != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.co_present_outlined),
              title: Text('Take the class: ${nextClass.chapter.title}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openClass(context, nextClass!),
            )
          else
            const ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(Icons.co_present_outlined),
              title: Text('Open any chapter and tap Start class'),
            ),
          if (weakRef != null && weakTopic != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.fitness_center_outlined),
              title: Text('Practise "$weakTopic"'),
              subtitle: Text(weakRef.chapter.title),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => ChapterScreen(chapterRef: weakRef, initialTab: 3))),
            ),
        ]),
      ),
    );
  }
}
