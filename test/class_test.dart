import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ncert_learn/app_services.dart';
import 'package:ncert_learn/models/catalogue.dart';
import 'package:ncert_learn/models/practice.dart';
import 'package:ncert_learn/offline/lesson_plan.dart';
import 'package:ncert_learn/offline/net_status.dart';
import 'package:ncert_learn/screens/class_screen.dart';
import 'package:ncert_learn/screens/parent_report_screen.dart';
import 'package:ncert_learn/services/auth_service.dart';
import 'package:ncert_learn/services/progress_service.dart';
import 'package:ncert_learn/services/rewards_service.dart';
import 'package:ncert_learn/widgets/class_cards.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

PracticeQuestion q(int n, {String chapter = 'c1', String topic = ''}) => PracticeQuestion(
      id: '$chapter.q$n',
      chapterId: chapter,
      q: 'Question $n',
      options: const ['A', 'B', 'C', 'D'],
      answer: 1,
      hint: 'hint',
      explain: 'because',
      topic: topic,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Catalogue cat;
  setUpAll(() async => cat = await Catalogue.load());

  test('a class is built from notes and questions: warm-up, a check after each idea, homework', () {
    final r = cat.chapterById('10-jemh1-1')!;
    final notes = cat.notes[r.chapter.id]!;
    // The chapter's first 5 questions (Class 10 chapters also have 10 more, ids ending .x1 to .x10).
    final qs = cat.questions[r.chapter.id]!.where((q) => !q.id.contains('.x')).toList();

    final plan = LessonPlan.build(chapter: r, notes: notes, questions: qs)!;
    expect(plan.steps.length, notes.ideas.length + 1, reason: 'an opening step, then one step per idea');
    expect(plan.steps.first.check, isNull);
    expect(plan.steps.skip(1).every((s) => s.check != null), isTrue);
    expect(plan.warmup.length, 1, reason: 'no chapter before, so one spare question warms up');
    final used = {...plan.warmup, for (final s in plan.steps) ?s.check, ...plan.homework};
    expect(used.length, plan.warmup.length + plan.steps.length - 1 + plan.homework.length,
        reason: 'no question is asked twice');

    // Basics from the chapter before go first; the spare question becomes homework.
    final withBasics = LessonPlan.build(
        chapter: r, notes: notes, questions: qs, warmupPool: [q(1, chapter: 'x'), q(2, chapter: 'x'), q(3, chapter: 'x')]);
    expect(withBasics!.warmup.map((e) => e.id), ['x.q1', 'x.q2']);
    expect(withBasics.homework.length, 1);

    // Each idea gets the question that shares the most words with it.
    final matched = LessonPlan.build(
      chapter: r,
      notes: StudyNotes(summary: 'S.', ideas: ['Photosynthesis makes food in leaves.', 'Magnets attract iron.'], quiz: []),
      questions: [
        PracticeQuestion(id: 'm', chapterId: 'c', q: 'What do magnets attract?', options: const ['iron', 'wood'], answer: 0, hint: '', explain: '', topic: 'Magnets'),
        PracticeQuestion(id: 'p', chapterId: 'c', q: 'Where is food made by photosynthesis?', options: const ['leaves', 'roots'], answer: 0, hint: '', explain: '', topic: 'Photosynthesis'),
      ],
    )!;
    expect([for (final s in matched.steps) s.check?.id], [null, 'p', 'm']);

    expect(LessonPlan.build(chapter: r, notes: null, questions: qs), isNull);
  });

  test('a class from the teacher server is read, and broken parts are left out', () {
    final r = cat.chapterById('10-jemh1-1')!;
    Map<String, dynamic> check(String t) =>
        {'q': t, 'options': ['a', 'b', 'c', 'd'], 'answer': 2, 'hint': 'h', 'explain': 'e', 'topic': 'T'};
    final plan = LessonPlan.fromJson({
      'warmup': [check('W?'), {'q': 'broken'}],
      'steps': [
        {'say': 'Step one.', 'board': 'One', 'check': check('S1?'), 'simpler': 'Easier.'},
        {'say': '', 'board': 'Empty'},
      ],
      'recap': 'Recap.',
      'keyPoints': ['K'],
      'homework': [check('H?')],
    }, r)!;
    expect(plan.fromServer, isTrue);
    expect(plan.warmup.length, 1);
    expect(plan.steps.single.simpler, 'Easier.');
    expect(plan.steps.single.check!.answerText, 'c');
    expect(plan.homework.single.chapterId, '10-jemh1-1');
    expect(LessonPlan.fromJson({'steps': []}, r), isNull);
  });

  test('stars and the daily streak', () async {
    SharedPreferences.setMockInitialValues({});
    var now = DateTime(2026, 12, 10, 9);
    final rw = RewardsService(clock: () => now);
    await rw.init();
    expect(rw.streak, 0);

    await rw.addStars(1);
    now = now.add(const Duration(days: 1));
    expect(rw.streak, 1, reason: 'yesterday still counts before studying today');
    expect(rw.learnedToday, isFalse);
    await rw.finishClass('c1', 'Chapter', right: 3, checks: 4);
    expect(rw.streak, 2);
    expect(rw.stars, 1 + RewardsService.starsPerClass);
    expect(rw.finishedClass('c1'), isTrue);

    now = now.add(const Duration(days: 2));
    expect(rw.streak, 0, reason: 'a missed day ends the streak');
    expect(rw.starsInLast(7), 1 + RewardsService.starsPerClass);
    expect(rw.classesInLast(7).single.right, 3);
    expect(rw.activeDaysInLast(7), 2);

    final again = RewardsService(clock: () => now);
    await again.init();
    expect(again.stars, rw.stars);
    expect(again.classes.single.title, 'Chapter');
  });

  test('class homework comes up in Revise today from tomorrow', () async {
    SharedPreferences.setMockInitialValues({});
    var now = DateTime(2026, 12, 10, 9);
    final p = ProgressService(clock: () => now);
    await p.init();
    await p.assignHomework([q(1), q(2)]);
    expect(p.dueToday(), isEmpty);
    now = now.add(const Duration(days: 1));
    expect(p.dueToday().length, 2);
    await p.recordPractice(q(3, topic: 'Fractions'), correct: false, given: 'A');
    expect(p.weakTopicsInLast(7), ['Fractions']);
    expect(p.attemptsInLast(7).length, 1);
  });

  testWidgets('a full class: warm-up, steps with checks, doubt pause, recap, stars and homework',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    late List<SingleChildWidget> providers;
    await tester.runAsync(() async =>
        providers = await startServices(auth: MockAuthService(), net: NetStatus.fixed(online: false)));
    final r = cat.chapterById('10-jemh1-4')!;
    await tester.pumpWidget(MultiProvider(
      providers: providers,
      child: MaterialApp(home: ClassScreen(chapterRef: r)),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // The warm-up asks questions from the chapter before, so both are in play.
    final qs = {
      for (final x in [...?cat.questions['10-jemh1-3'], ...cat.questions[r.chapter.id]!]) x.q: x,
    };
    var missedOne = false;
    var doubts = 0;
    for (var guard = 0; guard < 40; guard++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('You earned').evaluate().isNotEmpty ||
          find.textContaining('You earned').evaluate().isNotEmpty) {
        break;
      }
      final pick = find.text('Pick an answer');
      if (pick.evaluate().isNotEmpty) {
        final question = qs.values.firstWhere((x) => find.text(x.q).evaluate().isNotEmpty);
        if (!missedOne) {
          // A wrong first try explains the step another way and allows one more try.
          final wrong = question.options.firstWhere((o) => o != question.answerText);
          await tester.tap(find.widgetWithText(OutlinedButton, wrong));
          await tester.pump(const Duration(milliseconds: 50));
          expect(find.textContaining('another way').evaluate().isNotEmpty ||
              find.text('Quick refresher').evaluate().isNotEmpty, isTrue);
          missedOne = true;
        }
        await tester.tap(find.widgetWithText(OutlinedButton, question.answerText));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.widgetWithText(FilledButton, 'Next'));
        continue;
      }
      final noDoubt = find.widgetWithText(FilledButton, 'No doubt, continue');
      if (noDoubt.evaluate().isNotEmpty) {
        if (doubts == 0) {
          await tester.enterText(find.byType(TextField), 'Give me the key points');
          await tester.tap(find.byTooltip('Ask'));
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
          await tester.pump(const Duration(milliseconds: 50));
          expect(find.text('Teacher'), findsOneWidget, reason: 'the doubt is answered offline in the class');
          await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
        } else {
          await tester.tap(noDoubt);
        }
        doubts++;
        continue;
      }
      final finish = find.widgetWithText(FilledButton, 'Finish class');
      if (finish.evaluate().isNotEmpty) {
        expect(find.text('Key points'), findsOneWidget);
        await tester.tap(finish);
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        continue;
      }
      await tester.tap(find.widgetWithText(FilledButton, 'Next'));
    }
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('You earned'), findsOneWidget);
    expect(doubts, greaterThanOrEqualTo(2), reason: 'a pause in the middle and one at the end');

    final ctx = tester.element(find.byType(ClassScreen));
    final rewards = ctx.read<RewardsService>();
    expect(rewards.finishedClass(r.chapter.id), isTrue);
    expect(rewards.classes.single.right, rewards.classes.single.checks - 1, reason: 'one check was missed');
    expect(ctx.read<ProgressService>().dueLater, greaterThanOrEqualTo(1),
        reason: 'the missed question comes back in Revise today');

    // The parent report and the mentor card show the class.
    await tester.pumpWidget(MultiProvider(
      providers: providers,
      child: const MaterialApp(home: ParentReportScreen()),
    ));
    await tester.pump();
    expect(find.text('Weekly report for parents'), findsOneWidget);
    expect(find.text('1 of 7'), findsOneWidget);
    await tester.scrollUntilVisible(find.text(r.chapter.title), 200);
    expect(find.text(r.chapter.title), findsOneWidget);

    await tester.pumpWidget(MultiProvider(
      providers: providers,
      child: const MaterialApp(home: Scaffold(body: MentorCard())),
    ));
    await tester.pump();
    expect(find.text('Your plan for today'), findsOneWidget);
    expect(find.text('You have studied today. Well done!'), findsOneWidget);
  });
}

