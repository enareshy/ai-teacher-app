import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ncert_learn/app_services.dart';
import 'package:ncert_learn/main.dart';
import 'package:ncert_learn/models/catalogue.dart';
import 'package:ncert_learn/offline/answer_matcher.dart';
import 'package:ncert_learn/offline/answer_store.dart';
import 'package:ncert_learn/offline/net_status.dart';
import 'package:ncert_learn/offline/offline_paths.dart';
import 'package:ncert_learn/offline/offline_teacher.dart';
import 'package:ncert_learn/offline/pack_service.dart';
import 'package:ncert_learn/offline/sync_service.dart';
import 'package:ncert_learn/screens/chapter_screen.dart';
import 'package:ncert_learn/services/app_state.dart';
import 'package:ncert_learn/services/auth_service.dart';
import 'package:ncert_learn/services/consent_service.dart';
import 'package:ncert_learn/services/progress_service.dart';
import 'package:ncert_learn/services/teacher_api.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A teacher server that can be switched off, to test saving and syncing.
class FakeApi extends TeacherApi {
  FakeApi() : super(MockAuthService());
  bool reachable = false;
  final asked = <String>[];

  @override
  Future<PackContent?> pack(ChapterRef r) async => reachable
      ? PackContent(
          notes: StudyNotes(summary: 'Summary of ${r.chapter.title}.', ideas: ['Idea one.'], quiz: ['Q?']),
          answers: [ReadyAnswer(q: 'What is ${r.chapter.title}?', a: 'It is about ${r.chapter.title}.')],
        )
      : null;
  Map<String, dynamic>? synced;
  bool? syncedAdult;

  @override
  Future<TeacherReply> ask(ChapterRef r, String question, List<ChatTurn> history,
      {List<Mistake> mistakes = const []}) async {
    if (!reachable) return TeacherReply('', offline: true);
    asked.add(question);
    return TeacherReply('Full answer to: $question');
  }

  final consentSteps = <String>[];

  @override
  Future<ConsentReply> consentStart(String deviceId, String phoneE164, String purpose) async =>
      ConsentReply(ok: true, demo: true);

  @override
  Future<ConsentReply> consentVerify(String deviceId, String phoneE164, String code,
      String purpose, String noticeVersion) async {
    if (code != '123456') return ConsentReply(ok: false, message: 'That code is not right.');
    consentSteps.add(purpose);
    if (purpose == 'withdraw') synced = null; // the server deletes the backup
    return ConsentReply(ok: true, demo: true, parent: maskPhone(phoneE164), at: 1);
  }

  @override
  Future<bool> syncProgress(String deviceId, Map<String, dynamic> progress,
      {bool adult = false}) async {
    if (!reachable) return false;
    synced = progress;
    syncedAdult = adult;
    return true;
  }
}

/// Lets real async work (saving on the phone) finish, then redraws.
Future<void> pumpUntil(WidgetTester tester, Finder f) async {
  for (var i = 0; i < 60 && f.evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ready answers', () {
    final answers = [
      ReadyAnswer(q: 'What is an arithmetic progression?', a: 'AP', alts: ['define AP']),
      ReadyAnswer(q: 'What is the common difference?', a: 'd', alts: ['how to find d']),
      ReadyAnswer(q: 'What is the formula for the nth term of an AP?', a: 'an', alts: ['general term']),
      ReadyAnswer(q: 'How do I find the sum of the first n terms of an AP?', a: 'Sn'),
    ];
    final m = AnswerMatcher(answers);

    test('match questions asked in other words', () {
      expect(m.match('how do we find the common difference').best?.a, 'd');
      expect(m.match('formula of nth term').best?.a, 'an');
      expect(m.match('sum of first 20 terms').best?.a, 'Sn');
      expect(m.match('Define AP').best?.a, 'AP');
    });

    test('do not answer a question about something else', () {
      final r = m.match('who invented the microscope?');
      expect(r.best, isNull);
    });

    test('words are compared without simple endings', () {
      expect(AnswerMatcher.stem('progressions'), AnswerMatcher.stem('progression'));
      expect(AnswerMatcher.stem('differences'), AnswerMatcher.stem('difference'));
      expect(AnswerMatcher.stem('dividing'), AnswerMatcher.stem('divided'));
    });
  });

  group('offline teacher', () {
    late Catalogue cat;
    late OfflineTeacher teacher;
    late AnswerStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      cat = await Catalogue.load();
      final state = AppState();
      await state.init();
      store = AnswerStore(await SharedPreferences.getInstance());
      teacher = OfflineTeacher(catalogue: cat, state: state, store: store);
    });

    test('every bundled sample answer belongs to a real chapter', () {
      expect(cat.answers.length, greaterThanOrEqualTo(10));
      for (final id in cat.answers.keys) {
        expect(cat.chapterById(id), isNotNull, reason: id);
        expect(cat.answers[id], isNotEmpty);
      }
    });

    test('answers from ready answers, notes and practice questions', () async {
      final ap = cat.chapterById('10-jemh1-5')!;
      final a = await teacher.answer(ap, 'how do I find the common difference');
      expect(a.found, isTrue);
      expect(a.text, contains('common difference'));
      final summary = await teacher.answer(ap, 'Explain this chapter simply');
      expect(summary.found, isTrue);
      expect(summary.text, contains(cat.notes['10-jemh1-5']!.summary));
      final keys = await teacher.answer(ap, 'Give me the 5 key points');
      expect(keys.text, contains('•'));
      final quiz = await teacher.answer(ap, 'Quiz me with 3 questions');
      expect(quiz.text, contains('Practice tab'));
      final phys = cat.chapterById('us-phys-2')!;
      expect((await teacher.answer(phys, 'what is acceleration')).found, isTrue);
    });

    test('says when nothing fits and offers close questions', () async {
      final ap = cat.chapterById('10-jemh1-5')!;
      final a = await teacher.answer(ap, 'who wrote this book and when');
      expect(a.found, isFalse);
      expect(a.suggestions, isNotEmpty);
    });

    test('ready answers from a download pack are used', () async {
      // A chapter with no ready answers built into the app.
      final ch = cat.chapterById('10-jess3-1')!;
      expect((await teacher.answer(ch, 'what is the degree of a polynomial')).found, isFalse);
      await store.save(ch.chapter.id, [
        ReadyAnswer(q: 'What is the degree of a polynomial?', a: 'The highest power of the variable.'),
      ]);
      final a = await teacher.answer(ch, 'degree of polynomial meaning');
      expect(a.found, isTrue);
      expect(a.text, 'The highest power of the variable.');
      await store.delete(ch.chapter.id);
      expect(await store.has(ch.chapter.id), isFalse);
    });
  });

  group('parent consent', () {
    test('a child\'s progress stays on the phone until a parent agrees, and can be withdrawn',
        () async {
      SharedPreferences.setMockInitialValues({});
      final cat = await Catalogue.load();
      final progress = ProgressService();
      await progress.init();
      final net = NetStatus.fixed(online: false);
      final api = FakeApi()..reachable = true;
      final consent = ConsentService(api);
      await consent.init();
      expect(consent.needsAgeCheck, isTrue);
      await consent.setAge(AgeGroup.child);
      final sync =
          SyncService(api: api, catalogue: cat, progress: progress, net: net, consent: consent);
      await sync.init();
      expect(sync.deviceId, consent.deviceId);

      await progress.markRead('10-jemh1-5');
      await sync.syncNow();
      expect(api.synced, isNull, reason: 'no consent yet, so nothing leaves the phone');
      expect(consent.canBackup, isFalse);

      expect(await consent.sendCode('+919812345678', withdraw: false), isNull);
      expect(await consent.give('+919812345678', '111111'), contains('not right'));
      expect(consent.status, ConsentStatus.none);
      expect(await consent.give('+919812345678', '123456'), isNull);
      expect(consent.status, ConsentStatus.given);
      expect(consent.parent, '+91******5678');
      await sync.syncNow();
      expect((api.synced!['read'] as List), contains('10-jemh1-5'));
      expect(api.syncedAdult, isFalse);

      expect(await consent.withdraw('+919812345678', '123456'), isNull);
      expect(consent.status, ConsentStatus.withdrawn);
      expect(api.synced, isNull);
      await progress.markRead('10-jemh1-1');
      await sync.syncNow();
      expect(api.synced, isNull, reason: 'withdrawn, so nothing is sent again');
      expect(api.consentSteps, ['give', 'withdraw']);

      // Kept on the phone across a restart.
      final again = ConsentService(api);
      await again.init();
      expect(again.status, ConsentStatus.withdrawn);
      expect(again.age, AgeGroup.child);
      sync.dispose();
    });

    test('an adult\'s progress is backed up without a parent step', () async {
      SharedPreferences.setMockInitialValues({});
      final progress = ProgressService();
      await progress.init();
      final api = FakeApi()..reachable = true;
      final consent = ConsentService(api);
      await consent.init();
      await consent.setAge(AgeGroup.adult);
      final sync = SyncService(
          api: api,
          catalogue: await Catalogue.load(),
          progress: progress,
          net: NetStatus.fixed(online: false),
          consent: consent);
      await sync.init();
      await progress.markRead('10-jemh1-5');
      await sync.syncNow();
      expect(api.syncedAdult, isTrue);
      sync.dispose();
    });
  });

  group('sync later', () {
    test('saves doubts and progress offline and sends them when back online', () async {
      SharedPreferences.setMockInitialValues({});
      final cat = await Catalogue.load();
      final progress = ProgressService();
      await progress.init();
      final net = NetStatus.fixed(online: false);
      final api = FakeApi();
      final sync = SyncService(api: api, catalogue: cat, progress: progress, net: net);
      await sync.init();

      final ap = cat.chapterById('10-jemh1-5')!;
      await sync.queue(ap, 'Why is the sum formula n/2?');
      await progress.markRead(ap.chapter.id);
      expect(sync.pending, hasLength(1));
      expect(sync.progressWaiting, isTrue);

      await sync.syncNow(); // still unreachable: nothing lost
      expect(sync.pending, hasLength(1));

      api.reachable = true;
      await sync.syncNow();
      expect(sync.pending, isEmpty);
      expect(api.asked, ['Why is the sum formula n/2?']);
      expect(sync.unseenAnswers.single.answer, contains('Full answer'));
      expect(sync.progressWaiting, isFalse);
      expect((api.synced!['read'] as List), contains(ap.chapter.id));

      // Saved on the phone, so it survives a restart.
      final again = SyncService(api: api, catalogue: cat, progress: progress, net: net);
      await again.init();
      expect(again.unseenAnswers, hasLength(1));
      await again.markSeen(again.unseenAnswers);
      expect(again.unseenAnswers, isEmpty);
      sync.dispose();
      again.dispose();
    });
  });

  group('download packs', () {
    test('plans per subject and whole class, with sizes before download', () async {
      SharedPreferences.setMockInitialValues({});
      final cat = await Catalogue.load();
      final state = AppState();
      await state.init();
      final packs = PackService(
        api: FakeApi(),
        state: state,
        answers: AnswerStore(await SharedPreferences.getInstance()),
        catalogue: cat,
      );
      await packs.init();
      final plans = packs.plansFor(Curriculum.us, 11);
      expect(plans.last.subject, isNull);
      final physics = plans.firstWhere((p) => p.subject == 'Physics');
      expect(physics.chapters, isNotEmpty);
      expect(physics.hasPictures, isTrue);
      final size = await packs.measure(physics, checkOnline: false);
      expect(size.book, greaterThan(500000)); // measured page sizes
      expect(size.pictures, greaterThan(0));
      expect(size.total(withPictures: false), lessThan(size.total()));

      final ncert = packs.plansFor(Curriculum.ncert, 10).firstWhere((p) => p.subject == 'Mathematics');
      final n = await packs.measure(ncert, checkOnline: false);
      expect(n.exact, isFalse); // PDF sizes are estimates until NCERT is asked
      expect(n.book, ncert.chapters.length * PackService.pdfEstimate);

      // Tests have no folder on the phone, like the web version.
      expect(packs.canDownload, isFalse);
      expect(await packs.download(physics), isNull);
    });

    test('download, use offline, and delete a pack', () async {
      SharedPreferences.setMockInitialValues({});
      final dir = Directory.systemTemp.createTempSync('packs');
      OfflinePaths.setRootForTests(dir.path);
      addTearDown(() {
        OfflinePaths.setRootForTests(null);
        dir.deleteSync(recursive: true);
      });
      final cat = await Catalogue.load();
      final state = AppState();
      await state.init();
      final store = AnswerStore(await SharedPreferences.getInstance());
      final api = FakeApi()..reachable = true;
      final packs = PackService(api: api, state: state, answers: store, catalogue: cat);
      await packs.init();
      // Grade 3 science is taught by the teacher (no book files to fetch).
      final plan = packs.plansFor(Curriculum.us, 3).firstWhere((p) => p.subject == 'Science');
      final pack = await packs.download(plan, pictures: false);
      expect(pack, isNotNull);
      expect(pack!.complete, isTrue);
      expect(pack.teacherMissing, 0);
      expect(pack.bytes, greaterThan(0));
      final first = plan.chapters.first;
      expect(packs.chapterSaved(first.chapter.id), isTrue);
      expect(File(OfflinePaths.answers(first.chapter.id)!).existsSync(), isTrue);
      expect(state.cachedNotes(first.chapter.id), contains('Summary of'));

      final teacher = OfflineTeacher(catalogue: cat, state: state, store: store);
      final a = await teacher.answer(first, 'What is ${first.chapter.title}?');
      expect(a.found, isTrue);

      // Still there after a restart.
      final again = PackService(api: api, state: state, answers: store, catalogue: cat);
      await again.init();
      expect(again.installed.single.id, plan.id);

      await again.delete(again.installed.single);
      expect(again.installed, isEmpty);
      expect(again.chapterSaved(first.chapter.id), isFalse);
      expect(File(OfflinePaths.answers(first.chapter.id)!).existsSync(), isFalse);
    });
  });

  testWidgets('offline, the teacher gives a ready answer or saves the question', (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (call) async => 1);
    late Widget app;
    late Catalogue cat;
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({'voice.speak': false});
      app = MultiProvider(
        providers: await startServices(auth: MockAuthService(), net: NetStatus.fixed(online: false)),
        child: const AiTeacherApp(),
      );
      cat = await Catalogue.load();
    });
    await tester.pumpWidget(app);
    await tester.enterText(find.byType(TextField).at(1), '9876543210');
    await tester.ensureVisible(find.text('Send code'));
    await tester.tap(find.text('Send code'));
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField).first, '123456');
    await tester.ensureVisible(find.text('Verify and start'));
    await tester.tap(find.text('Verify and start'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('I am 18 or older'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('You are offline'), findsOneWidget);

    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(
        builder: (_) => ChapterScreen(chapterRef: cat.chapterById('10-jemh1-5')!, initialTab: 4)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'how to find the common difference');
    await tester.tap(find.byTooltip('Send'));
    await pumpUntil(tester, find.text('Ready answer, offline'));
    expect(find.text('Ready answer, offline'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'who wrote this book and when');
    await tester.tap(find.byTooltip('Send'));
    await pumpUntil(tester, find.text('Saved for later'));
    expect(find.text('Saved for later'), findsOneWidget);
    final ctx = tester.element(find.byType(ChapterScreen));
    expect(ctx.read<SyncService>().pending.single.question, 'who wrote this book and when');

    // The Videos tab offers the spoken lesson instead of videos.
    await tester.tap(find.text('Videos'));
    await tester.pumpAndSettle();
    expect(find.text('Videos need the internet'), findsOneWidget);
    expect(find.text('Spoken lesson'), findsOneWidget);

    // Close the app and let any short timers (lesson voice, retries) finish,
    // so a slow test machine doesn't leave one pending.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 3));
  });
}
