import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/catalogue.dart';
import '../services/app_state.dart';
import '../services/progress_service.dart';
import '../services/achievements.dart' as game;
import '../services/rewards_service.dart';
import '../layout.dart';
import '../services/subject_progress.dart';
import 'progress_screen.dart';

/// A weekly report for parents, made on the phone from the last 7 days.
/// It stays on this phone unless a parent agreed to the backup (see BackupNote).
class ParentReportScreen extends StatelessWidget {
  const ParentReportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cat = context.read<Catalogue>();
    final name = context.watch<AppState>().name;
    final rewards = context.watch<RewardsService>();
    final progress = context.watch<ProgressService>();

    final days = rewards.activeDaysInLast(7);
    final classes = rewards.classesInLast(7);
    final attempts = progress.attemptsInLast(7);
    final right = attempts.where((a) => a.correct).length;
    final pct = attempts.isEmpty ? null : (right * 100 / attempts.length).round();
    final weak = progress.weakTopicsInLast(7).take(5).toList();
    final chapters = {for (final a in attempts) a.chapterId, for (final c in classes) c.chapterId};
    final mastered = [
      for (final id in chapters)
        if (progress.status(id) == ChapterStatus.mastered) cat.chapterById(id)?.chapter.title ?? id
    ];
    final due = progress.dueToday().length;
    final state = context.watch<AppState>();
    final tracker = trackerOf(context);
    final level = tracker.levelsWithActivity(state.curriculum, current: state.classNo)
        .where((l) => l.number == state.classNo)
        .firstOrNull;
    final subjects = level == null ? const <SubjectProgress>[] : tracker.forLevel(level);

    String advice;
    if (days == 0) {
      advice = 'No study on this phone in the last 7 days. Ten minutes a day, with one class or one '
          'revision set, makes a big difference.';
    } else if (pct != null && pct < 60) {
      advice = 'Practice scores are low this week. Ask your child to retake the class for the weak '
          'topics below, and to use the doubt pause to ask questions.';
    } else if (days < 4) {
      advice = 'Good work this week. Studying on more days, even briefly, will help the learning stay.';
    } else {
      advice = 'A strong week. Keep the daily habit going.';
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Weekly report for parents')),
      body: Readable(child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(name.isEmpty ? 'The last 7 days' : '$name\'s last 7 days', style: t.textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 10, children: [
            _Stat(label: 'Days studied', value: '$days of 7'),
            _Stat(label: 'Study time', value: studyTime(progress.studySeconds(days: 7))),
            _Stat(label: 'Classes finished', value: '${classes.length}'),
            _Stat(label: 'Questions answered', value: '${attempts.length}'),
            _Stat(label: 'Right first try', value: pct == null ? '-' : '$pct%'),
            _Stat(label: 'Stars this week', value: '${rewards.starsInLast(7)}'),
            _Stat(label: 'Streak', value: '${rewards.streak} day${rewards.streak == 1 ? '' : 's'}'),
            _Stat(label: 'Level', value: '${rewards.level.number}: ${rewards.level.name}'),
            _Stat(label: 'Badges', value: '${rewards.badges.length} of ${game.Award.all.length}'),
          ]),
          if (rewards.badges.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final id in rewards.badges.keys)
                if (game.Award.byId(id) case final b?)
                  Chip(avatar: Icon(b.icon, size: 18, color: Colors.amber), label: Text(b.title)),
            ]),
          ],
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.tips_and_updates_outlined),
              title: const Text('What this means'),
              subtitle: Text(advice),
            ),
          ),
          if (classes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Classes', style: t.textTheme.titleMedium),
            for (final c in classes.reversed)
              ListTile(
                dense: true,
                leading: const Icon(Icons.co_present_outlined),
                title: Text(c.title),
                trailing: c.checks == 0 ? null : Text('${c.right}/${c.checks}'),
              ),
          ],
          if (level != null) ...[
            const SizedBox(height: 12),
            Text('By subject · ${level.label}', style: t.textTheme.titleMedium),
            const SizedBox(height: 4),
            for (final s in subjects)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(s.name),
                subtitle: Text([
                  '${s.mastered} of ${s.total} chapters mastered',
                  if (s.accuracy != null) '${s.accuracy}% right first try',
                  '${studyTime(s.secondsThisWeek)} this week',
                  if (s.weakTopics.isNotEmpty) 'practise ${s.weakTopics.first}',
                ].join(' · ')),
                trailing: SizedBox(
                  width: 56,
                  child: LinearProgressIndicator(value: s.completion, minHeight: 6),
                ),
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => SubjectProgressScreen(level: level, subject: s.subject),
                )),
              ),
          ],
          const SizedBox(height: 12),
          Text('Needs more practice', style: t.textTheme.titleMedium),
          if (weak.isEmpty)
            const ListTile(dense: true, title: Text('Nothing this week.'))
          else
            for (final w in weak)
              ListTile(dense: true, leading: const Icon(Icons.fitness_center_outlined), title: Text(w)),
          if (mastered.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Mastered', style: t.textTheme.titleMedium),
            for (final m in mastered)
              ListTile(dense: true, leading: const Icon(Icons.verified_outlined), title: Text(m)),
          ],
          if (due > 0)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text('$due revision question${due == 1 ? ' is' : 's are'} waiting in Revise today.'),
            ),
          const SizedBox(height: 16),
          const BackupNote(),
        ],
      )),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Container(
      width: 150,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: t.textTheme.headlineSmall),
        Text(label, style: t.textTheme.bodySmall),
      ]),
    );
  }
}
