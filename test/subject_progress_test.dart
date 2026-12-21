import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ncert_learn/app_services.dart';
import 'package:ncert_learn/screens/parent_report_screen.dart';
import 'package:ncert_learn/screens/progress_screen.dart';
import 'package:ncert_learn/services/auth_service.dart';
import 'package:provider/provider.dart';
import 'package:ncert_learn/models/catalogue.dart';
import 'package:ncert_learn/models/practice.dart';
import 'package:ncert_learn/offline/net_status.dart';
import 'package:ncert_learn/offline/sync_service.dart';
import 'package:ncert_learn/services/app_state.dart';
import 'package:ncert_learn/services/progress_service.dart';
import 'package:ncert_learn/services/rewards_service.dart';
import 'package:ncert_learn/services/subject_progress.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'offline_test.dart' show FakeApi;

PracticeQuestion q(String chapter, int n, {String? topic}) => PracticeQuestion(
      id: '$chapter.q$n',
      chapterId: chapter,
      q: 'Question $n',
      options: const ['A', 'B', 'C', 'D'],
      answer: 1,
      hint: 'hint',
      explain: 'because',
      topic: topic ?? 'Topic $n',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('study time', () {
    test('counts time on screen, skips quick looks, caps long stretches and pauses in the background', () async {
      SharedPreferences.setMockInitialValues({});
      var now = DateTime(2026, 12, 21, 10);
      final p = ProgressService(clock: () => now);
      await p.init();

      p.startStudy('c1');
      now = now.add(const Duration(minutes: 10));
      p.stopStudy('c1');
      await Future<void>.delayed(Duration.zero);
      expect(p.studySeconds(days: 1), 600);

      p.startStudy('c1');
      now = now.add(const Duration(seconds: 3));
      p.stopStudy('c1');
      await Future<void>.delayed(Duration.zero);
      expect(p.studySeconds(days: 1), 600, reason: 'under 5 seconds does not count');

      p.startStudy('c2');
      now = now.add(const Duration(hours: 3));
      p.stopStudy('c2');
      await Future<void>.delayed(Duration.zero);
      expect(p.studySeconds(days: 1, chapters: {'c2'}), ProgressService.maxStretch.inSeconds,
          reason: 'a phone left open counts 30 minutes at most');

      // Backgrounded time doesn't count; a class opened from a chapter takes the time.
      p.startStudy('c1');
      now = now.add(const Duration(minutes: 1));
      p.pauseStudy();
      now = now.add(const Duration(hours: 1));
      p.resumeStudy();
      now = now.add(const Duration(minutes: 1));
      p.startStudy('c3');
      now = now.add(const Duration(minutes: 2));
      p.stopStudy('c3');
      now = now.add(const Duration(minutes: 1));
      p.stopStudy('c1');
      await Future<void>.delayed(Duration.zero);
      expect(p.studySeconds(days: 1, chapters: {'c1'}), 600 + 180);
      expect(p.studySeconds(days: 1, chapters: {'c3'}), 120);

      // Next week, this time is last week's.
      now = now.add(const Duration(days: 7));
      expect(p.studySeconds(days: 7), 0);
      expect(p.studySeconds(days: 7, endDaysAgo: 7), 600 + 180 + 120 + 1800);

      await p.recordVideo('c1', 'vid1');
      await p.recordVideo('c1', 'vid1');
      await p.recordVideo('c1', 'vid2');
      expect(p.videosIn('c1'), hasLength(2), reason: 'a video counts once');

      final again = ProgressService(clock: () => now);
      await again.init();
      expect(again.studyTotals()['c1'], 780);
      expect(again.watched('c1', 'vid2'), isTrue);
      expect(again.snapshot()['study'], isNotEmpty);
      expect(again.snapshot()['videos'], hasLength(2));
    });
  });

  group('subject tracker', () {
    test('groups chapters, scores, time, videos and classes by subject', () async {
      SharedPreferences.setMockInitialValues({});
      final cat = await Catalogue.load();
      var now = DateTime(2026, 12, 21, 18);
      final p = ProgressService(clock: () => now);
      final r = RewardsService(clock: () => now);
      await p.init();
      await r.init();
      final tracker = SubjectTracker(catalogue: cat, progress: p, rewards: r, clock: () => now);
      final class10 = cat.classes.firstWhere((c) => c.number == 10);

      // Maths: chapter 1 mastered (4 of 5), chapter 2 read, chapter 3 one wrong answer.
      for (var i = 1; i <= 5; i++) {
        await p.recordPractice(q('10-jemh1-1', i), correct: i != 2, given: 'x');
      }
      await p.markRead('10-jemh1-2');
      await p.recordPractice(q('10-jemh1-3', 1, topic: 'Graphs of polynomials'), correct: false, given: 'x');
      p.addStudySeconds('10-jemh1-1', 1200);
      await p.recordVideo('10-jemh1-1', 'v1');
      await r.finishClass('10-jemh1-1', 'Real numbers', right: 3, checks: 4);
      await Future<void>.delayed(Duration.zero);

      final subjects = tracker.forLevel(class10);
      final maths = subjects.firstWhere((s) => s.name == 'Mathematics');
      expect(maths.total, 14);
      expect(maths.mastered, 1);
      expect(maths.practised, 1);
      expect(maths.read, 1);
      expect((maths.right, maths.tried), (4, 6));
      expect(maths.accuracy, 67);
      expect(maths.secondsThisWeek, 1200);
      expect(maths.videos, 1);
      expect(maths.classes, 1);
      expect(maths.weakTopics, containsAll(['Topic 2', 'Graphs of polynomials']));
      expect(maths.answersThisWeek, 6);
      expect(maths.lastStudied, isNotNull);
      expect(maths.nextStep, startsWith('Practise'));

      final science = subjects.firstWhere((s) => s.name == 'Science');
      expect(science.hasActivity, isFalse);
      expect(science.accuracy, isNull);
      expect(science.nextStep, startsWith('Not started'));

      // Social Science has four books; all count as one subject.
      expect(subjects.firstWhere((s) => s.name == 'Social Science').total, 22);

      expect(tracker.levelsWithActivity(Curriculum.ncert, current: 7).map((l) => l.number), [7, 10]);

      final report = tracker.report(curriculum: Curriculum.ncert, current: 10);
      expect(report.containsKey('name'), isFalse, reason: 'the backup holds no name');
      final levels = report['levels'] as List;
      expect(levels, hasLength(1));
      final rows = (levels.single as Map)['subjects'] as List;
      expect(rows.length, class10.subjects.length, reason: 'the current class lists every subject');
      final row = rows.firstWhere((x) => (x as Map)['name'] == 'Mathematics') as Map;
      expect(row['minutesWeek'], 20);
      expect(row['mastered'], 1);
      expect(row['weak'], contains('Graphs of polynomials'));

      // A week later the time moves to last week.
      now = now.add(const Duration(days: 7));
      final later = tracker.forSubject(class10.subjects.first);
      expect(later.secondsThisWeek, 0);
      expect(later.secondsLastWeek, 1200);
      expect(later.answersLastWeek, 6);
    });

    test('study time reads well', () {
      expect(studyTime(0), '0 min');
      expect(studyTime(20), 'under a minute');
      expect(studyTime(600), '10 min');
      expect(studyTime(3600), '1 h');
      expect(studyTime(3900), '1 h 5 min');
    });
  });

  test('the backup carries stars, classes and the subject report once a parent agreed', () async {
    SharedPreferences.setMockInitialValues({'profile.class': 10});
    final cat = await Catalogue.load();
    final p = ProgressService();
    final r = RewardsService();
    final state = AppState();
    await Future.wait([p.init(), r.init(), state.init()]);
    final api = FakeApi()..reachable = true;
    final sync = SyncService(
        api: api, catalogue: cat, progress: p, net: NetStatus.fixed(online: true), rewards: r, state: state);
    await sync.init();
    await p.markRead('10-jesc1-1');
    await r.finishClass('10-jesc1-1', 'Chemical reactions', right: 2, checks: 2);
    await sync.syncNow();
    final sent = api.synced!;
    expect(sent['read'], contains('10-jesc1-1'));
    expect((sent['rewards'] as Map)['stars'], RewardsService.starsPerClass);
    final report = sent['report'] as Map;
    expect(report['current'], 10);
    final science = ((report['levels'] as List).single['subjects'] as List)
        .firstWhere((x) => (x as Map)['name'] == 'Science') as Map;
    expect(science['read'], 1);
    expect(science['classes'], 1);
    sync.dispose();
  });

  testWidgets('My progress shows each subject, and the parent report lists them too', (tester) async {
    SharedPreferences.setMockInitialValues({'profile.class': 10, 'consent.age': 'child'});
    late List<dynamic> providers;
    await tester.runAsync(() async {
      providers = await startServices(auth: MockAuthService(), net: NetStatus.fixed(online: false));
    });
    late BuildContext ctx;
    await tester.pumpWidget(MultiProvider(
      providers: providers.cast(),
      child: MaterialApp(home: Builder(builder: (c) {
        ctx = c;
        return const ProgressScreen();
      })),
    ));
    await tester.pumpAndSettle();
    expect(find.text('My progress'), findsOneWidget);
    expect(find.text('Class 10'), findsOneWidget);
    expect(find.text('Mathematics'), findsOneWidget);
    expect(find.textContaining('0 of 14 chapters mastered'), findsOneWidget);

    final p = ctx.read<ProgressService>();
    await tester.runAsync(() async {
      for (var i = 1; i <= 5; i++) {
        await p.recordPractice(q('10-jemh1-1', i), correct: true, given: 'B');
      }
      p.addStudySeconds('10-jemh1-1', 900);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('1 of 14 chapters mastered'), findsOneWidget);
    expect(find.text('100% right first try'), findsOneWidget);
    expect(find.text('15 min this week'), findsWidgets);

    await tester.tap(find.text('Mathematics'));
    await tester.pumpAndSettle();
    expect(find.text('Mathematics · Class 10'), findsOneWidget);
    expect(find.textContaining('Mastered · 5/5 right · 15 min'), findsOneWidget);

    Navigator.of(ctx).push(MaterialPageRoute<void>(builder: (_) => const ParentReportScreen()));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('By subject · Class 10'), 300);
    await tester.scrollUntilVisible(find.textContaining('1 of 14 chapters mastered · 100%'), 300);
    expect(find.textContaining('1 of 14 chapters mastered · 100% right first try'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('When a parent agrees'), 300);
    expect(find.textContaining('When a parent agrees'), findsOneWidget);
  });
}
