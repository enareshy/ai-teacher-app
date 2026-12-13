import 'package:flutter_test/flutter_test.dart';
import 'package:ncert_learn/models/practice.dart';
import 'package:ncert_learn/services/progress_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

PracticeQuestion q(int n, {String chapter = 'c1'}) => PracticeQuestion(
      id: '$chapter.q$n',
      chapterId: chapter,
      q: 'Question $n',
      options: const ['A', 'B', 'C', 'D'],
      answer: 1,
      hint: 'hint',
      explain: 'because',
      topic: 'Topic $n',
    );

void main() {
  test('missed questions come back after 1, 3, 7 and 21 days, then leave', () async {
    SharedPreferences.setMockInitialValues({});
    var now = DateTime(2026, 12, 1, 18);
    final p = ProgressService(clock: () => now);
    await p.init();

    await p.recordPractice(q(1), correct: false, given: 'A');
    await p.recordPractice(q(2), correct: true, given: 'B');
    expect(p.dueToday(), isEmpty, reason: 'nothing is due the same day');
    expect(p.status('c1'), ChapterStatus.practised);
    expect(p.weakTopics('c1'), ['Topic 1']);
    expect(p.recentMistakes('c1').single.given, 'A');

    for (final gap in ProgressService.intervals) {
      now = now.add(Duration(days: gap));
      expect(p.dueToday().map((e) => e.id), ['c1.q1'], reason: 'due after $gap days');
      await p.recordReview(q(1), correct: true);
      expect(p.dueToday(), isEmpty);
    }
    expect(p.dueLater, 0, reason: 'learned after four right answers');

    // Saved data survives a restart.
    final again = ProgressService(clock: () => now);
    await again.init();
    expect(again.score('c1'), (right: 1, tried: 2));
  });

  test('a chapter is mastered at 80% of at least five questions', () async {
    SharedPreferences.setMockInitialValues({});
    final p = ProgressService();
    await p.init();
    expect(p.status('c2'), ChapterStatus.notStarted);
    await p.markRead('c2');
    expect(p.status('c2'), ChapterStatus.read);
    for (var i = 1; i <= 5; i++) {
      await p.recordPractice(q(i, chapter: 'c2'), correct: i != 3, given: 'x');
    }
    expect(p.status('c2'), ChapterStatus.mastered);
  });
}
