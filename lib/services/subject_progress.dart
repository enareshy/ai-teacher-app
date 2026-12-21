import '../models/catalogue.dart';
import 'progress_service.dart';
import 'rewards_service.dart';

/// How a student is doing in one subject of one class, worked out on the
/// phone from what [ProgressService] and [RewardsService] keep.
class SubjectProgress {
  SubjectProgress({
    required this.subject,
    required this.chapters,
    required this.statuses,
    required this.right,
    required this.tried,
    required this.answersThisWeek,
    required this.answersLastWeek,
    required this.secondsThisWeek,
    required this.secondsLastWeek,
    required this.secondsTotal,
    required this.videos,
    required this.classes,
    required this.ideas,
    required this.weakTopics,
    required this.lastStudied,
  });

  final Subject subject;
  final List<Chapter> chapters;

  /// Chapter id -> where the student stands in it.
  final Map<String, ChapterStatus> statuses;

  /// Latest answer to each question: right on the first try, out of tried.
  final int right;
  final int tried;
  final int answersThisWeek;
  final int answersLastWeek;
  final int secondsThisWeek;
  final int secondsLastWeek;
  final int secondsTotal;
  final int videos;

  /// Chapters with a finished class.
  final int classes;

  /// Key ideas learned in Notes.
  final int ideas;

  /// Topics whose latest answer is still wrong, most missed first.
  final List<String> weakTopics;
  final DateTime? lastStudied;

  String get name => subject.name;
  int get total => chapters.length;
  int count(ChapterStatus s) => statuses.values.where((x) => x == s).length;
  int get mastered => count(ChapterStatus.mastered);
  int get practised => count(ChapterStatus.practised);
  int get read => count(ChapterStatus.read);
  int get started => total - count(ChapterStatus.notStarted);

  /// Percent right on the first try, or null with no answers yet.
  int? get accuracy => tried == 0 ? null : (right * 100 / tried).round();

  /// A 0 to 1 score for the progress bar: mastered counts in full, practised
  /// half and read a quarter.
  double get completion => total == 0 ? 0 : (mastered + practised * 0.5 + read * 0.25) / total;

  bool get hasActivity => started > 0 || secondsTotal > 0 || videos > 0 || classes > 0;

  /// What the student could do next in this subject, in plain words.
  String get nextStep {
    if (!hasActivity) return 'Not started yet. Open the first chapter to begin.';
    if (weakTopics.isNotEmpty) return 'Practise ${weakTopics.first} again.';
    if (accuracy != null && accuracy! < 60) return 'Retake the class for the chapters with low scores.';
    if (practised > 0) return 'Answer a few more questions to master the chapters you have practised.';
    if (read > 0) return 'Try the practice questions for the chapters you have read.';
    return 'Keep going with the next chapter.';
  }

  /// The compact form sent in the progress backup, for the parent page on the
  /// teacher server. Chapter names are left out; only counts and topics go.
  Map<String, dynamic> toJson() => {
        'name': name,
        'total': total,
        'mastered': mastered,
        'practised': practised,
        'read': read,
        'right': right,
        'tried': tried,
        'answersWeek': answersThisWeek,
        'answersLastWeek': answersLastWeek,
        'minutesWeek': (secondsThisWeek / 60).round(),
        'minutesLastWeek': (secondsLastWeek / 60).round(),
        'minutesTotal': (secondsTotal / 60).round(),
        'videos': videos,
        'classes': classes,
        'ideas': ideas,
        'weak': weakTopics.take(5).toList(),
        'last': lastStudied?.millisecondsSinceEpoch,
      };
}

/// Builds subject progress for a class, and the report for the backup.
class SubjectTracker {
  SubjectTracker({required this.catalogue, required this.progress, required this.rewards, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final Catalogue catalogue;
  final ProgressService progress;
  final RewardsService rewards;
  final DateTime Function() _clock;

  /// Every subject of [level], in the catalogue's order.
  List<SubjectProgress> forLevel(ClassLevel level) => [for (final s in level.subjects) forSubject(s)];

  SubjectProgress forSubject(Subject s) {
    final chapters = [for (final b in s.books) ...b.chapters];
    final ids = {for (final c in chapters) c.id};
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);
    final weekStart = today.subtract(const Duration(days: 6)).millisecondsSinceEpoch;
    final lastWeekStart = today.subtract(const Duration(days: 13)).millisecondsSinceEpoch;

    var right = 0, tried = 0, thisWeek = 0, lastWeek = 0, ideas = 0, videos = 0;
    final weak = <String, int>{};
    int? last;
    void seen(int at) {
      if (last == null || at > last!) last = at;
    }

    final statuses = <String, ChapterStatus>{};
    for (final c in chapters) {
      statuses[c.id] = progress.status(c.id);
      final sc = progress.score(c.id);
      right += sc.right;
      tried += sc.tried;
      for (final t in progress.weakTopics(c.id)) {
        weak[t] = (weak[t] ?? 0) + 1;
      }
      for (final a in progress.attemptsIn(c.id)) {
        if (a.at >= weekStart) {
          thisWeek++;
        } else if (a.at >= lastWeekStart) {
          lastWeek++;
        }
        seen(a.at);
      }
      final v = progress.videosIn(c.id);
      videos += v.length;
      for (final w in v) {
        seen(w.at);
      }
      final day = progress.lastStudyDay(c.id);
      if (day != null) seen(day.millisecondsSinceEpoch);
      ideas += rewards.learnedIdeas(c.id).length;
    }
    final classChapters = <String>{};
    for (final c in rewards.classes) {
      if (ids.contains(c.chapterId)) {
        classChapters.add(c.chapterId);
        seen(c.at);
      }
    }
    final totals = progress.studyTotals();
    return SubjectProgress(
      subject: s,
      chapters: chapters,
      statuses: statuses,
      right: right,
      tried: tried,
      answersThisWeek: thisWeek,
      answersLastWeek: lastWeek,
      secondsThisWeek: progress.studySeconds(days: 7, chapters: ids),
      secondsLastWeek: progress.studySeconds(days: 7, endDaysAgo: 7, chapters: ids),
      secondsTotal: ids.fold(0, (n, id) => n + (totals[id] ?? 0)),
      videos: videos,
      classes: classChapters.length,
      ideas: ideas,
      weakTopics: weak.keys.toList()..sort((a, b) => weak[b]!.compareTo(weak[a]!)),
      lastStudied: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last!),
    );
  }

  /// Every chapter id the student has done anything in.
  Set<String> _touched() => {
        ...progress.studyTotals().keys,
        for (final c in rewards.classes) c.chapterId,
        ...progress.chaptersWithActivity,
      };

  /// Classes (or grades) with any activity, plus [current] if given, in order.
  List<ClassLevel> levelsWithActivity(Curriculum cur, {int? current}) {
    final touched = _touched();
    return [
      for (final l in catalogue.classesFor(cur))
        if (l.number == current ||
            l.subjects.any((s) => s.books.any((b) => b.chapters.any((c) => touched.contains(c.id)))))
          l
    ];
  }

  /// The report sent with the progress backup: each class with activity and
  /// its subjects. It holds no name: the backup is kept under the phone's
  /// random id, as the parent's consent notice says.
  Map<String, dynamic> report({required Curriculum curriculum, int? current}) => {
        'curriculum': curriculum.key,
        'current': current,
        'streak': rewards.streak,
        'stars': rewards.stars,
        'daysWeek': rewards.activeDaysInLast(7),
        'minutesWeek': (progress.studySeconds(days: 7) / 60).round(),
        'levels': [
          for (final l in levelsWithActivity(curriculum, current: current))
            {
              'label': l.label,
              'subjects': [
                for (final s in forLevel(l))
                  if (s.hasActivity || l.number == current) s.toJson()
              ],
            }
        ],
        'at': _clock().millisecondsSinceEpoch,
      };
}

/// "1 h 5 min", "12 min" or "under a minute".
String studyTime(int seconds) {
  final m = (seconds / 60).round();
  if (m < 1) return seconds > 0 ? 'under a minute' : '0 min';
  if (m < 60) return '$m min';
  final h = m ~/ 60, r = m % 60;
  return r == 0 ? '$h h' : '$h h $r min';
}
