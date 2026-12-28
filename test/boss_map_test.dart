import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ncert_learn/models/catalogue.dart';
import 'package:ncert_learn/models/practice.dart';
import 'package:ncert_learn/play/boss.dart';
import 'package:ncert_learn/play/boss_screen.dart';
import 'package:ncert_learn/play/chapter_map.dart';
import 'package:ncert_learn/services/progress_service.dart';
import 'package:ncert_learn/services/rewards_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

PracticeQuestion _q(String chapter, int i, {String topic = 't'}) => PracticeQuestion(
      id: '$chapter.q$i',
      chapterId: chapter,
      q: 'Question $i of $chapter?',
      options: ['right $i', 'wrong a$i', 'wrong b$i', 'wrong c$i'],
      answer: 0,
      hint: 'hint',
      explain: 'Because $i.',
      topic: topic,
    );

StudyNotes _notes(String chapter) => StudyNotes(
      summary: 'Summary of $chapter',
      ideas: [for (var i = 0; i < 4; i++) 'Idea $i of $chapter explained.'],
      quiz: const [],
      labels: [for (var i = 0; i < 4; i++) 'Label $i'],
    );

/// A small catalogue: one subject, one book of three chapters. Chapters 1
/// and 2 have questions and notes; chapter 3 has none.
Catalogue _cat() {
  final chapters = [
    Chapter(id: 'c1', no: 1, title: 'First world'),
    Chapter(id: 'c2', no: 2, title: 'Second world'),
    Chapter(id: 'c3', no: 3, title: 'Third world'),
  ];
  final book = Book(id: 'b', title: 'Test book', chapterCount: 3, chapters: chapters);
  return Catalogue(
    classes: [
      ClassLevel(number: 7, subjects: [Subject(name: 'Science', books: [book])])
    ],
    videos: const {},
    notes: {'c1': _notes('c1'), 'c2': _notes('c2')},
    questions: {
      'c1': [for (var i = 0; i < 5; i++) _q('c1', i, topic: i < 2 ? 'Acids' : 'Bases')],
      'c2': [for (var i = 0; i < 5; i++) _q('c2', i)],
    },
  );
}

Future<({ProgressService p, RewardsService r})> _services() async {
  SharedPreferences.setMockInitialValues({});
  final p = ProgressService();
  await p.init();
  final r = RewardsService();
  await r.init();
  return (p: p, r: r);
}

Widget _wrap(Catalogue cat, ProgressService p, RewardsService r, Widget child) => MultiProvider(
      providers: [
        Provider<Catalogue>.value(value: cat),
        ChangeNotifierProvider<ProgressService>.value(value: p),
        ChangeNotifierProvider<RewardsService>.value(value: r),
      ],
      child: MaterialApp(home: child),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('boss battle rules', () {
    test('the pool adds key-idea questions to the practice questions', () {
      final cat = _cat();
      final pool = BossBattle.poolFor(cat, 'c1');
      expect(pool.length, 9, reason: '5 practice questions and 4 key ideas');
      expect(pool.where((q) => q.id.startsWith(BossBattle.madePrefix)).length, 4);
      for (final q in pool) {
        expect(q.options.toSet().length, q.options.length, reason: q.id);
        expect(q.answer, inInclusiveRange(0, q.options.length - 1));
      }
      expect(BossBattle.canFight(cat, 'c1'), isTrue);
      expect(BossBattle.canFight(cat, 'c3'), isFalse, reason: 'no questions');
    });

    test('a chapter with only its practice questions is too thin for a boss', () {
      final cat = Catalogue(classes: const [], videos: const {}, notes: const {}, questions: {
        'x': [for (var i = 0; i < 5; i++) _q('x', i)],
      });
      expect(BossBattle.canFight(cat, 'x'), isFalse);
    });

    test('weak topics always make it into the battle, and answers stay right after shuffling', () {
      final pool = [
        for (var i = 0; i < 12; i++) _q('c', i, topic: i == 11 ? 'Weak one' : 'Fine'),
      ];
      for (var seed = 0; seed < 30; seed++) {
        final picked = BossBattle.pick(
          pool: pool,
          weakTopics: const ['weak one'],
          answeredRight: {for (var i = 0; i < 6; i++) 'c.q$i'},
          rand: math.Random(seed),
        );
        expect(picked.length, BossBattle.rounds);
        expect(picked.map((q) => q.id), contains('c.q11'));
        // Questions not yet answered right come before ones already right.
        for (var i = 6; i < 11; i++) {
          expect(picked.map((q) => q.id), contains('c.q$i'));
        }
        for (final q in picked) {
          final n = int.parse(q.id.split('.q').last);
          expect(q.answerText, 'right $n');
        }
      }
    });

    test('younger classes get more time', () {
      final q = _q('c', 1);
      expect(BossBattle.secondsFor(3, q), greaterThan(BossBattle.secondsFor(10, q)));
    });

    test('every NCERT chapter with questions and notes gets a boss battle', () async {
      final cat = await Catalogue.load();
      var chapters = 0;
      final covered = <String>[];
      final missing = <String>[];
      for (final c in cat.classes) {
        for (final s in c.subjects) {
          for (final b in s.books) {
            for (final ch in b.chapters) {
              chapters++;
              if (BossBattle.canFight(cat, ch.id)) {
                covered.add(ch.id);
                final picked = BossBattle.pick(pool: BossBattle.poolFor(cat, ch.id), rand: math.Random(1));
                expect(picked.length, BossBattle.rounds, reason: ch.id);
                expect(picked.map((q) => q.id).toSet().length, BossBattle.rounds, reason: ch.id);
              } else {
                missing.add('${c.number} ${s.name}: ${b.title} ${ch.no}. ${ch.title}');
              }
            }
          }
        }
      }
      // ignore: avoid_print
      print('Boss battles: ${covered.length} of $chapters NCERT chapters. Too few questions: ${missing.length}');
      for (final m in missing) {
        // ignore: avoid_print
        print('  no boss: $m');
      }
      expect(chapters, greaterThan(1500));
      expect(covered.length, greaterThanOrEqualTo(1500));
      expect(missing.length, lessThanOrEqualTo(10));
    });

    test('Class 9 and 10 chapters have 10 more checked questions, so a boss has 15 of its own to pick from', () async {
      final cat = await Catalogue.load();
      final ten = cat.classes.firstWhere((c) => c.number == 10);
      var more = 0;
      for (final s in ten.subjects) {
        for (final b in s.books) {
          for (final ch in b.chapters) {
            final extra = (cat.questions[ch.id] ?? const <PracticeQuestion>[]).where((q) => q.id.contains('.x')).toList();
            if (extra.isEmpty) continue;
            more++;
            expect(extra.length, 10, reason: ch.id);
            for (final q in extra) {
              expect(q.options.length, 4, reason: q.id);
              expect(q.options.toSet().length, 4, reason: q.id);
              expect(q.topic, isNotEmpty, reason: q.id);
            }
            expect({for (final q in cat.questions[ch.id]!) q.q}.length, cat.questions[ch.id]!.length,
                reason: 'no repeated question in ${ch.id}');
          }
        }
      }
      expect(more, greaterThanOrEqualTo(119));
      final nine = cat.classes.firstWhere((c) => c.number == 9);
      final nineMore = [for (final s in nine.subjects) for (final b in s.books) for (final ch in b.chapters) if ((cat.questions[ch.id] ?? const []).any((q) => q.id.contains('.x'))) ch.id];
      expect(nineMore.length, greaterThanOrEqualTo(132));
    });

    test('Classes 1 to 8, 11 and 12 also have 10 more checked questions per chapter', () async {
      final cat = await Catalogue.load();
      final counts = <int, int>{};
      for (final cl in cat.classes.where((c) => const [1, 2, 3, 4, 5, 6, 7, 8, 11, 12].contains(c.number))) {
        for (final s in cl.subjects) {
          for (final b in s.books) {
            for (final ch in b.chapters) {
              final all = cat.questions[ch.id] ?? const <PracticeQuestion>[];
              final extra = all.where((q) => q.id.contains('.x')).toList();
              if (extra.isEmpty) continue;
              counts[cl.number] = (counts[cl.number] ?? 0) + 1;
              expect(extra.length, 10, reason: ch.id);
              for (final q in extra) {
                expect(q.options.toSet().length, 4, reason: q.id);
                expect(q.answer, inInclusiveRange(0, 3), reason: q.id);
                expect(q.topic, isNotEmpty, reason: q.id);
              }
              expect({for (final q in all) q.q}.length, all.length, reason: 'no repeated question in ${ch.id}');
            }
          }
        }
      }
      expect(counts[11], greaterThanOrEqualTo(326));
      expect(counts[12], greaterThanOrEqualTo(286));
      expect((counts[6] ?? 0) + (counts[7] ?? 0) + (counts[8] ?? 0), greaterThanOrEqualTo(176));
      expect([for (var c = 1; c <= 5; c++) counts[c] ?? 0].reduce((a, b) => a + b), greaterThanOrEqualTo(270));
    });
  });

  group('boss rewards', () {
    test('a win pays once, a better win pays the difference, and badges follow', () async {
      final s = await _services();
      final r = s.r;
      expect(await r.bossResult('c1', won: false, heartsLeft: 0, starsForWin: BossBattle.starsFor(0)), 0);
      expect(r.bossBeaten('c1'), isFalse);
      expect(await r.bossResult('c1', won: true, heartsLeft: 1, starsForWin: BossBattle.starsFor(1)), 12);
      expect(r.bossBeaten('c1'), isTrue);
      expect(r.badges.containsKey('boss_1'), isTrue);
      expect(r.badges.containsKey('boss_flawless'), isFalse);
      expect(await r.bossResult('c1', won: true, heartsLeft: 1, starsForWin: BossBattle.starsFor(1)), 0,
          reason: 'the same result again pays nothing');
      expect(await r.bossResult('c1', won: true, heartsLeft: 3, starsForWin: BossBattle.starsFor(3)), 4);
      expect(r.badges.containsKey('boss_flawless'), isTrue);
      expect(r.boss('c1')!.wins, 3);
      expect(r.boss('c1')!.tries, 4);
      expect(r.stars, 16);

      // Kept on the phone.
      final again = RewardsService();
      await again.init();
      expect(again.bossBeaten('c1'), isTrue);
      expect(again.boss('c1')!.bestHearts, 3);
      expect(again.snapshot()['bosses'], isNotNull);
    });
  });

  group('chapter map', () {
    test('worlds open one after another', () async {
      final s = await _services();
      final cat = _cat();
      final cl = cat.classes.first;
      List<ChapterWorld> worlds() => ChapterMap.worlds(
            classNo: 7,
            subject: cl.subjects.first,
            book: cl.subjects.first.books.first,
            cat: cat,
            rewards: s.r,
            progress: s.p,
          );
      var w = worlds();
      expect(w.map((x) => x.state), [WorldState.open, WorldState.locked, WorldState.locked]);
      expect(w.first.current, isTrue);
      expect(w.map((x) => x.hasBoss), [true, true, false]);

      await s.r.bossResult('c1', won: true, heartsLeft: 2, starsForWin: BossBattle.starsFor(2));
      w = worlds();
      expect(w.map((x) => x.state), [WorldState.beaten, WorldState.open, WorldState.locked]);
      expect(w[1].current, isTrue);

      // Mastering the practice also finishes a chapter.
      for (final q in cat.questions['c2']!) {
        await s.p.recordPractice(q, correct: true, given: q.answerText);
      }
      w = worlds();
      expect(w[1].state, WorldState.beaten);
      expect(w[2].state, WorldState.open);

      // A chapter with no boss is finished by reading it.
      await s.p.markRead('c3');
      expect(worlds()[2].state, WorldState.beaten);
    });

    testWidgets('the map shows worlds, and an open world offers its boss', (tester) async {
      late ({ProgressService p, RewardsService r}) s;
      await tester.runAsync(() async => s = await _services());
      final cat = _cat();
      final cl = cat.classes.first;
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_wrap(cat, s.p, s.r, ChapterMapScreen(classNo: 7, subject: cl.subjects.first)));
      await tester.pumpAndSettle();
      expect(find.text('0 of 3 worlds finished'), findsOneWidget);
      expect(find.text('🔒'), findsNWidgets(2));
      await tester.tap(find.byKey(const ValueKey('world-c2')));
      await tester.pumpAndSettle();
      expect(find.textContaining('to open this one'), findsOneWidget);
      expect(find.text('Fight the boss'), findsNothing);
      await tester.tapAt(const Offset(200, 50));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('world-c1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fight the boss'));
      await tester.pumpAndSettle();
      expect(find.byType(BossBattleScreen), findsOneWidget);
      expect(find.text('Start the battle'), findsOneWidget);
    });
  });

  group('boss battle screen', () {
    ChapterRef ref(Catalogue cat, String id) {
      final cl = cat.classes.first;
      final s = cl.subjects.first;
      final b = s.books.first;
      return ChapterRef(classNo: 7, subject: s, book: b, chapter: b.chapters.firstWhere((c) => c.id == id));
    }

    testWidgets('answering every question right beats the boss and opens the next world', (tester) async {
      late ({ProgressService p, RewardsService r}) s;
      await tester.runAsync(() async => s = await _services());
      final cat = _cat();
      final qs = BossBattle.pick(pool: BossBattle.poolFor(cat, 'c1'), rand: math.Random(3));
      await tester.pumpWidget(_wrap(
          cat, s.p, s.r, BossBattleScreen(chapterRef: ref(cat, 'c1'), questions: qs, next: ref(cat, 'c2'))));
      await tester.tap(find.text('Start the battle'));
      await tester.pump();
      for (final q in qs) {
        await tester.ensureVisible(find.text(q.answerText));
        await tester.tap(find.text(q.answerText));
        await tester.pump();
        expect(find.text('Hit! ⚔️'), findsOneWidget);
        final next = find.textContaining(RegExp(r'^(Next question|Finish the battle)$'));
        await tester.ensureVisible(next);
        await tester.tap(next);
        await tester.pump();
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Boss beaten!'), findsOneWidget);
      expect(find.text('+${BossBattle.starsFor(3)} stars'), findsOneWidget);
      expect(find.textContaining('Second world'), findsWidgets);
      expect(s.r.bossBeaten('c1'), isTrue);
      expect(s.p.score('c1').tried, 5, reason: 'the chapter\'s own questions count as practice');
    });

    testWidgets('running out of time costs a heart, and three losses end the battle', (tester) async {
      late ({ProgressService p, RewardsService r}) s;
      await tester.runAsync(() async => s = await _services());
      final cat = _cat();
      final qs = BossBattle.pick(pool: BossBattle.poolFor(cat, 'c1'), rand: math.Random(5));
      await tester.pumpWidget(_wrap(cat, s.p, s.r, BossBattleScreen(chapterRef: ref(cat, 'c1'), questions: qs)));
      await tester.tap(find.text('Start the battle'));
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        final secs = BossBattle.secondsFor(7, qs[i]);
        for (var k = 0; k < secs; k++) {
          await tester.pump(const Duration(seconds: 1));
        }
        expect(find.text('Time is up. You lose a heart.'), findsOneWidget);
        final next = find.textContaining(RegExp(r'^(Next question|See how it went)$'));
        await tester.ensureVisible(next);
        await tester.tap(next);
        await tester.pump();
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('The boss won this time'), findsOneWidget);
      expect(s.r.bossBeaten('c1'), isFalse);
      expect(s.r.boss('c1')!.tries, 1);
    });
  });
}
