import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ncert_learn/app_services.dart';
import 'package:ncert_learn/models/catalogue.dart';
import 'package:ncert_learn/offline/net_status.dart';
import 'package:ncert_learn/screens/badges_screen.dart';
import 'package:ncert_learn/services/achievements.dart';
import 'package:ncert_learn/services/auth_service.dart';
import 'package:ncert_learn/services/rewards_service.dart';
import 'package:ncert_learn/widgets/celebrations.dart';
import 'package:ncert_learn/widgets/notes_tab.dart';
import 'package:ncert_learn/widgets/notes_views.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('rewards game', () {
    late DateTime now;
    late RewardsService r;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      now = DateTime(2026, 12, 15, 10);
      r = RewardsService(clock: () => now);
      await r.init();
    });

    test('a key idea gives a star once, and all ideas complete the map', () async {
      expect(await r.learnIdea('c1', 0, 2), 1);
      expect(await r.learnIdea('c1', 0, 2), 0, reason: 'the same idea again earns nothing');
      expect(r.stars, 1);
      expect(r.badges.containsKey('first_star'), isTrue);
      expect(r.badges.containsKey('idea_collector'), isFalse);
      await r.learnIdea('c1', 1, 2);
      expect(r.allIdeasLearned('c1', 2), isTrue);
      expect(r.badges.containsKey('idea_collector'), isTrue);
      final shown = r.takeCelebrations().map((c) => c.title).toList();
      expect(shown, contains('Mind map complete'));
      expect(shown, contains('New badge: Idea collector'));
      expect(r.hasCelebrations, isFalse);
    });

    test('a quick win pays stars once a day per chapter and keeps the best score', () async {
      expect(await r.quickWin('c1', 3), 5, reason: '3 right plus 2 for a perfect score');
      expect(await r.quickWin('c1', 3), 0, reason: 'only once a day');
      expect(r.quickWinBest('c1'), 3);
      expect(r.badges.containsKey('quick_win'), isTrue);
      expect(await r.quickWin('c2', 1), 1);
      now = now.add(const Duration(days: 1));
      expect(await r.quickWin('c1', 2), 2);
      expect(r.quickWinBest('c1'), 3);
    });

    test('levels go up with stars and the daily goal is celebrated once', () async {
      expect(r.level.name, 'Beginner');
      await r.addStars(RewardsService.dailyGoal);
      expect(r.level.number, 2);
      final titles = r.takeCelebrations().map((c) => c.title).toList();
      expect(titles, contains('Level 2: Explorer'));
      expect(titles, contains('Daily goal reached'));
      await r.addStars(1);
      expect(r.takeCelebrations().map((c) => c.title), isNot(contains('Daily goal reached')));
      expect(Level.of(0).name, 'Beginner');
      expect(Level.of(1000).name, 'Legend');
      expect(Level.after(Level.of(1000)), isNull);
    });

    test('listening, badges and learned ideas are kept on the device', () async {
      expect(await r.listened('c1'), RewardsService.starsPerListen);
      expect(await r.listened('c1'), 0);
      await r.learnIdea('c1', 3, 8);
      final again = RewardsService(clock: () => now);
      await again.init();
      expect(again.learnedIdeas('c1'), {3});
      expect(again.badges.containsKey('good_listener'), isTrue);
      expect(again.stars, r.stars);
      expect(again.snapshot()['level'], 1);
    });
  });

  group('notes', () {
    late Catalogue cat;
    late List<SingleChildWidget> providers;

    Future<void> start(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(() async {
        providers = await startServices(auth: MockAuthService(), net: NetStatus.fixed(online: false));
        cat = await Catalogue.load();
      });
    }

    Future<void> show(WidgetTester tester, Widget w) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MultiProvider(
        providers: providers,
        child: MaterialApp(
          builder: (context, child) => CelebrationHost(child: child!),
          home: Scaffold(body: w),
        ),
      ));
      await tester.pump();
    }

    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 1));
    }

    testWidgets('Maths chapter 1 notes are swipe cards with pictures, a mind map and a quick win', (tester) async {
      await start(tester);
      final ref = cat.chapterById('10-jemh1-1')!;
      final notes = cat.notes['10-jemh1-1']!;
      expect(notes.hasHindi, isTrue);
      expect(notes.labels.length, notes.ideas.length);
      await show(tester, NotesTab(chapterRef: ref));

      // The summary card comes first.
      expect(find.text('In one minute'), findsOneWidget);
      expect(find.text('Cards'), findsOneWidget);
      expect(find.text('Listen'), findsOneWidget);

      // Next card: the first key idea, with its worked example.
      await tester.tap(find.byTooltip('Next card'));
      await tester.pumpAndSettle();
      expect(find.text('Key idea 1 of ${notes.ideas.length}'), findsOneWidget);
      expect(find.text(notes.label(0)), findsOneWidget);
      expect(find.text(notes.visual(0)!), findsOneWidget);

      // Got it earns a star and a celebration banner.
      await tester.tap(find.text('Got it'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final rewards = Provider.of<RewardsService>(tester.element(find.byType(NotesTab)), listen: false);
      expect(rewards.learnedIdeas('10-jemh1-1'), {0});
      expect(rewards.stars, 1);
      expect(find.text('New badge: First star'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // The mind map shows every idea, the learned one filled in.
      await tester.tap(find.text('Mind map'));
      await tester.pumpAndSettle();
      expect(find.text('You learned 1 of ${notes.ideas.length} ideas. Tap an idea to open its card.'), findsOneWidget);
      for (var i = 0; i < notes.ideas.length; i++) {
        expect(find.text(notes.label(i)), findsOneWidget);
      }
      // Tapping an idea opens its card.
      await tester.tap(find.text(notes.label(2)));
      await tester.pumpAndSettle();
      expect(find.text('Key idea 3 of ${notes.ideas.length}'), findsOneWidget);

      // Hindi notes are there for this chapter.
      await tester.tap(find.text('हिंदी'));
      await tester.pumpAndSettle();
      expect(find.text(notes.hiIdeas[2]), findsOneWidget);

      // The quick win uses the chapter's own questions.
      await tester.tap(find.text('Mind map'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quick win'));
      await tester.pumpAndSettle();
      expect(find.byType(QuickWinScreen), findsOneWidget);
      expect(find.text('Question 1 of 3'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('Listen tells the student when the device cannot read aloud', (tester) async {
      await start(tester);
      await show(tester, NotesTab(chapterRef: cat.chapterById('10-jemh1-1')!));
      await tester.tap(find.text('Listen'));
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 400));
      }
      expect(find.textContaining('couldn\'t read aloud'), findsOneWidget);
      expect(find.text('Listen'), findsOneWidget, reason: 'listening stopped');
      await finish(tester);
    });

    testWidgets('cards and mind map fit a small phone', (tester) async {
      await start(tester);
      final ref = cat.chapterById('10-jemh1-1')!;
      await tester.pumpWidget(MultiProvider(
        providers: providers,
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(360, 640)),
            child: Scaffold(body: SizedBox(width: 360, height: 560, child: NotesTab(chapterRef: ref))),
          ),
        ),
      ));
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byTooltip('Next card'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Mind map'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await finish(tester);
    });

    testWidgets('the badges screen shows the level, the goal and locked badges', (tester) async {
      await start(tester);
      await show(tester, const BadgesScreen());
      expect(find.text('Level 1: Beginner'), findsOneWidget);
      expect(find.text('Badges: 0 of ${Award.all.length}'), findsOneWidget);
      expect(find.textContaining('no ranking against other children'), findsOneWidget);
      await finish(tester);
    });
  });

  test('quick win questions come from the chapter, ready answers or the notes', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final cat = await Catalogue.load();
    final day = DateTime(2026, 12, 15);
    final own = quickWinQuestions(
        chapterId: '10-jemh1-1', bundled: cat.questions['10-jemh1-1']!, ready: const [], now: day);
    expect(own.length, 3);
    expect(own.every((q) => q.chapterId == '10-jemh1-1' && !q.id.startsWith('quickwin.')), isTrue);

    final ready = cat.answers['10-jesc1-1']!;
    final made = quickWinQuestions(chapterId: '10-jesc1-1', bundled: const [], ready: ready, now: day);
    expect(made.length, 3);
    for (final q in made) {
      expect(q.options.length, 4);
      expect(q.options.toSet().length, 4, reason: 'no repeated options');
      expect(ready.map((a) => a.q), contains(q.q));
    }

    final fromNotes = quickWinQuestions(
        chapterId: '10-jemh1-4', bundled: const [], ready: const [], notes: cat.notes['10-jemh1-4'], now: day);
    expect(fromNotes.length, 3);
    expect(fromNotes.first.q, startsWith('Which key idea is this about?'));
  });
}
