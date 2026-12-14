import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ncert_learn/app_services.dart';
import 'package:ncert_learn/models/catalogue.dart';
import 'package:ncert_learn/offline/net_status.dart';
import 'package:ncert_learn/services/auth_service.dart';
import 'package:ncert_learn/services/teacher_api.dart';
import 'package:ncert_learn/widgets/notes_tab.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Test builds have no teacher server: nothing should wait for one.
void main() {
  late Catalogue cat;
  late List<SingleChildWidget> providers;

  Future<void> start(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() async {
      providers = await startServices(
        auth: MockAuthService(),
        net: NetStatus.fixed(online: false),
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
      await show(tester, '7-gecu1-5');
      expect(find.text('About these notes'), findsOneWidget);
      expect(find.text('How to study this chapter'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    },
  );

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
