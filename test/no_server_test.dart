import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ncert_learn/app_services.dart';
import 'package:ncert_learn/models/catalogue.dart';
import 'package:ncert_learn/offline/net_status.dart';
import 'package:ncert_learn/services/auth_service.dart';
import 'package:ncert_learn/services/teacher_api.dart';
import 'package:ncert_learn/widgets/notes_tab.dart';
import 'package:ncert_learn/widgets/teacher_tab.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Test builds have no teacher server: nothing should wait for one.
void main() {
  late Catalogue cat;
  late List<SingleChildWidget> providers;

  Future<void> start(WidgetTester tester, {bool online = false}) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() async {
      providers = await startServices(
        auth: MockAuthService(),
        net: NetStatus.fixed(online: online),
      );
      cat = await Catalogue.load();
    });
  }

  Future<void> show(WidgetTester tester, String chapterId) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: providers,
        child: MaterialApp(
          home: Scaffold(
            body: NotesTab(chapterRef: cat.chapterById(chapterId)!),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
  }

  testWidgets('a chapter with built-in notes shows its summary at once', (
    tester,
  ) async {
    await start(tester);
    await show(tester, '10-jemh1-1');
    expect(find.text('In one minute'), findsOneWidget);
    expect(find.textContaining('Demo notes'), findsNothing);
    await finish(tester);
  });

  testWidgets(
    'any other chapter shows clear demo notes at once, with no spinner',
    (tester) async {
      await start(tester);
      await show(tester, '9-reva-hindi-as-third-language-r3-1');
      expect(find.text('About these notes'), findsOneWidget);
      expect(find.text('How to study this chapter'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    },
  );

  testWidgets('a Class 10 Science chapter shows its written notes at once', (tester) async {
    await start(tester);
    await show(tester, '10-jesc1-1');
    expect(find.textContaining('balanced chemical equation'), findsWidgets);
    expect(find.textContaining('ready answers saved in the app'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(find.text('List'));
    await tester.pumpAndSettle();
    expect(find.text('Key ideas'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('online with no server, Ask gives a ready answer or says the AI teacher is not set up',
      (tester) async {
    await start(tester, online: true);
    await tester.pumpWidget(MultiProvider(
      providers: providers,
      child: MaterialApp(home: Scaffold(body: TeacherTab(chapterRef: cat.chapterById('10-jemh1-1')!))),
    ));
    await tester.pump();
    Future<void> ask(String q) async {
      await tester.enterText(find.byType(TextField).last, q);
      await tester.tap(find.byTooltip('Send'));
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
      }
      await tester.pump(const Duration(seconds: 1));
    }

    await ask('What is a prime number?');
    expect(find.textContaining('whole number greater than 1'), findsWidgets);
    await ask('Why is the sky blue?');
    expect(find.textContaining('isn\'t set up in this test app'), findsOneWidget);
    expect(find.textContaining('back online'), findsNothing);
    await finish(tester);
  });

  test('teacher calls answer at once when the build has no server', () async {
    final c = await Catalogue.load();
    final api = TeacherApi(MockAuthService());
    final r = c.chapterById('7-gecu1-5')!;
    final watch = Stopwatch()..start();
    final notes = await api.notes(r);
    final reply = await api.ask(r, 'What is a chemical change?', const []);
    final lesson = await api.lesson(r);
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    expect(notes.summary, startsWith('Demo notes'));
    expect(reply.demo && reply.offline, isTrue);
    expect(lesson, isNull);
  });
}
