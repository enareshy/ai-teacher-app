import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../layout.dart';
import '../models/catalogue.dart';
import '../offline/sync_service.dart';
import '../services/app_state.dart';
import '../services/consent_service.dart';
import '../services/progress_service.dart';
import '../services/rewards_service.dart';
import '../services/subject_progress.dart';
import 'chapter_screen.dart';

SubjectTracker trackerOf(BuildContext context) => SubjectTracker(
      catalogue: context.read<Catalogue>(),
      progress: context.watch<ProgressService>(),
      rewards: context.watch<RewardsService>(),
    );

/// The student's progress in each subject of their class: chapters, scores,
/// study time, videos and what to do next.
class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  int? _level;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final state = context.watch<AppState>();
    final tracker = trackerOf(context);
    final progress = context.watch<ProgressService>();
    final rewards = context.watch<RewardsService>();
    final levels = tracker.levelsWithActivity(state.curriculum, current: state.classNo);
    final level = levels.where((l) => l.number == (_level ?? state.classNo)).firstOrNull ??
        levels.firstOrNull;

    final week = progress.studySeconds(days: 7);
    final lastWeek = progress.studySeconds(days: 7, endDaysAgo: 7);

    return Scaffold(
      appBar: AppBar(title: const Text('My progress')),
      body: Readable(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(spacing: 10, runSpacing: 10, children: [
              StatBox(label: 'Study time this week', value: studyTime(week), note: _trend(week, lastWeek)),
              StatBox(label: 'Days studied this week', value: '${rewards.activeDaysInLast(7)} of 7'),
              StatBox(label: 'Streak', value: '${rewards.streak} day${rewards.streak == 1 ? '' : 's'}'),
            ]),
            const SizedBox(height: 16),
            if (level == null)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.school_outlined),
                  title: Text('Choose your class on the home screen to see your subjects here.'),
                ),
              )
            else ...[
              if (levels.length > 1)
                Wrap(spacing: 8, children: [
                  for (final l in levels)
                    ChoiceChip(
                      label: Text(l.label),
                      selected: l.number == level.number,
                      onSelected: (_) => setState(() => _level = l.number),
                    ),
                ])
              else
                Text(level.label, style: t.textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final s in tracker.forLevel(level))
                SubjectCard(
                  progress: s,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => SubjectProgressScreen(level: level, subject: s.subject),
                  )),
                ),
            ],
            const SizedBox(height: 12),
            const BackupNote(),
          ],
        ),
      ),
    );
  }
}

/// "Up from 20 min last week" and the like, or null with nothing to compare.
String? _trend(int now, int before) {
  if (now == 0 && before == 0) return null;
  if (before == 0) return 'Nothing last week';
  if (now > before) return 'Up from ${studyTime(before)} last week';
  if (now < before) return 'Down from ${studyTime(before)} last week';
  return 'Same as last week';
}

/// One subject: a progress bar, the main numbers and the next step.
class SubjectCard extends StatelessWidget {
  const SubjectCard({super.key, required this.progress, this.onTap});
  final SubjectProgress progress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = progress;
    final acc = s.accuracy;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(s.name, style: t.textTheme.titleMedium)),
              if (s.lastStudied != null)
                Text(_ago(s.lastStudied!), style: t.textTheme.bodySmall),
              if (onTap != null) const Icon(Icons.chevron_right),
            ]),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: s.completion,
                minHeight: 8,
                semanticsLabel: '${s.name} progress',
              ),
            ),
            const SizedBox(height: 6),
            Text('${s.mastered} of ${s.total} chapters mastered'
                '${s.practised > 0 ? ' · ${s.practised} practised' : ''}'
                '${s.read > 0 ? ' · ${s.read} read' : ''}'),
            const SizedBox(height: 8),
            Wrap(spacing: 16, runSpacing: 6, children: [
              _Mini(icon: Icons.check_circle_outline, text: acc == null ? 'No answers yet' : '$acc% right first try'),
              _Mini(icon: Icons.timer_outlined, text: '${studyTime(s.secondsThisWeek)} this week'),
              _Mini(icon: Icons.play_circle_outline, text: '${s.videos} video${s.videos == 1 ? '' : 's'}'),
              _Mini(icon: Icons.co_present_outlined, text: '${s.classes} class${s.classes == 1 ? '' : 'es'}'),
            ]),
            if (s.weakTopics.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final w in s.weakTopics.take(3))
                  Chip(
                    avatar: const Icon(Icons.fitness_center_outlined, size: 16),
                    label: Text(w),
                    visualDensity: VisualDensity.compact,
                  ),
              ]),
            ],
            const SizedBox(height: 6),
            Text(s.nextStep, style: t.textTheme.bodySmall),
          ]),
        ),
      ),
    );
  }
}

String _ago(DateTime d) {
  final now = DateTime.now();
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays;
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  return '$days days ago';
}

class _Mini extends StatelessWidget {
  const _Mini({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 4),
        Text(text, style: Theme.of(context).textTheme.bodySmall),
      ]);
}

/// Every chapter of one subject with its status, score, time and videos.
class SubjectProgressScreen extends StatelessWidget {
  const SubjectProgressScreen({super.key, required this.level, required this.subject});
  final ClassLevel level;
  final Subject subject;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cat = context.read<Catalogue>();
    final tracker = trackerOf(context);
    final progress = context.watch<ProgressService>();
    final s = tracker.forSubject(subject);
    final totals = progress.studyTotals();
    return Scaffold(
      appBar: AppBar(title: Text('${subject.name} · ${level.label}')),
      body: Readable(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SubjectCard(progress: s),
            const SizedBox(height: 8),
            for (final b in subject.books) ...[
              if (subject.books.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                  child: Text(b.title, style: t.textTheme.titleSmall),
                ),
              for (final c in b.chapters)
                Builder(builder: (context) {
                  final status = s.statuses[c.id] ?? ChapterStatus.notStarted;
                  final sc = progress.score(c.id);
                  final secs = totals[c.id] ?? 0;
                  final vids = progress.videosIn(c.id).length;
                  final bits = [
                    status.label,
                    if (sc.tried > 0) '${sc.right}/${sc.tried} right',
                    if (secs > 0) studyTime(secs),
                    if (vids > 0) '$vids video${vids == 1 ? '' : 's'}',
                  ];
                  return ListTile(
                    leading: _StatusIcon(status),
                    title: Text('${c.no}. ${c.title}'),
                    subtitle: Text(bits.join(' · ')),
                    onTap: () {
                      final r = cat.chapterById(c.id);
                      if (r != null) {
                        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChapterScreen(chapterRef: r)));
                      }
                    },
                  );
                }),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon(this.status);
  final ChapterStatus status;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (icon, color) = switch (status) {
      ChapterStatus.mastered => (Icons.verified, Colors.green),
      ChapterStatus.practised => (Icons.edit_note, cs.primary),
      ChapterStatus.read => (Icons.menu_book_outlined, cs.secondary),
      ChapterStatus.notStarted => (Icons.radio_button_unchecked, cs.outline),
    };
    return Icon(icon, color: color, semanticLabel: status.label);
  }
}

/// A small box with a big number, used on the progress and parent screens.
class StatBox extends StatelessWidget {
  const StatBox({super.key, required this.label, required this.value, this.note});
  final String label;
  final String value;
  final String? note;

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
        if (note != null) Text(note!, style: t.textTheme.labelSmall),
      ]),
    );
  }
}

/// Says where this progress is kept: only on the phone, or also backed up.
class BackupNote extends StatelessWidget {
  const BackupNote({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final consent = context.watch<ConsentService>();
    final sync = context.watch<SyncService>();
    final String text;
    if (!sync.backupAllowed) {
      text = consent.age == AgeGroup.child
          ? 'This progress is kept on this phone. When a parent agrees in Parent consent, it is also '
              'backed up to the teacher server, and the parent can see it on their own phone.'
          : 'This progress is kept on this phone.';
    } else if (sync.progressWaiting) {
      text = 'This progress is kept on this phone and will be backed up when the internet is back.';
    } else {
      text = consent.age == AgeGroup.child
          ? 'This progress is kept on this phone and backed up to the teacher server. A parent can see '
              'it on their own phone with the number that gave consent.'
          : 'This progress is kept on this phone and backed up to the teacher server.';
    }
    return Text(text, style: t.textTheme.bodySmall, textAlign: TextAlign.center);
  }
}
