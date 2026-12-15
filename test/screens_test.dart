import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ncert_learn/app_services.dart';
import 'package:ncert_learn/main.dart';
import 'package:ncert_learn/offline/net_status.dart';
import 'package:ncert_learn/models/catalogue.dart';
import 'package:ncert_learn/openstax/openstax_loader.dart';
import 'package:ncert_learn/screens/section_screen.dart';
import 'package:ncert_learn/screens/chapter_screen.dart';
import 'package:ncert_learn/screens/subjects_screen.dart';
import 'package:ncert_learn/services/auth_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Widget> buildApp({bool online = false}) async {
  SharedPreferences.setMockInitialValues({});
  return MultiProvider(
    providers: await startServices(auth: MockAuthService(), net: NetStatus.fixed(online: online)),
    child: const AiTeacherApp(),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('demo sign-in leads to the class picker, then subjects and chapters',
      (tester) async {
    late Widget app;
    await tester.runAsync(() async => app = await buildApp());
    await tester.pumpWidget(app);
    expect(find.text('Send code'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(1), '9876543210');
    await tester.ensureVisible(find.text('Send code'));
    await tester.tap(find.text('Send code'));
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField).first, '000000');
    await tester.ensureVisible(find.text('Verify and start'));
    await tester.tap(find.text('Verify and start'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('not right'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '123456');
    await tester.ensureVisible(find.text('Verify and start'));
    await tester.tap(find.text('Verify and start'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('I am 18 or older'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Which class are you in?'), findsOneWidget);

    await tester.ensureVisible(find.text('10'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();
    expect(find.byType(SubjectsScreen), findsOneWidget);
    await tester.tap(find.text('Science').first);
    await tester.pumpAndSettle();
    expect(find.textContaining("Chemical Reactions"), findsWidgets);
  });

  testWidgets('practice marks answers at once and shows the hint after a wrong try',
      (tester) async {
    late Widget app;
    await tester.runAsync(() async {
      app = await buildApp();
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
    expect(find.text('Revise today'), findsOneWidget);

    final cat = await tester.runAsync(Catalogue.load);
    final ref = cat!.chapterById('10-jemh1-5')!;
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (_) => ChapterScreen(chapterRef: ref, initialTab: 3)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Start practice'), findsOneWidget);
    await tester.tap(find.textContaining('Start practice'));
    await tester.pumpAndSettle();
    expect(find.text('What is the common difference of 3, 7, 11, 15, …?'), findsOneWidget);

    await tester.tap(find.text('7'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Not quite'), findsOneWidget);
    await tester.tap(find.text('4'));
    await tester.pumpAndSettle();
    expect(find.text('Right on the second try.'), findsOneWidget);
    expect(find.text('Next question'), findsOneWidget);
  });

  testWidgets('US STEM: pick the syllabus and grade, then read a book page in the app',
      (tester) async {
    late Widget app;
    await tester.runAsync(() async => app = await buildApp());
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

    await tester.tap(find.text('US STEM'));
    await tester.pumpAndSettle();
    expect(find.text('Which grade are you in?'), findsOneWidget);
    await tester.ensureVisible(find.text('11'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('11'));
    await tester.pumpAndSettle();
    expect(find.text('Grade 11'), findsOneWidget);
    await tester.tap(find.text('Physics').first);
    await tester.pumpAndSettle();
    expect(find.text('Motion in One Dimension'), findsOneWidget);

    await tester.tap(find.text('Motion in One Dimension'));
    await tester.pumpAndSettle();
    expect(find.text('Relative Motion, Distance, and Displacement'), findsOneWidget);
    final ref = (await tester.runAsync(Catalogue.load))!.chapterById('us-phys-2')!;
    await tester.runAsync(() => OpenStaxLoader.page(ref.book, ref.chapter.sections[1].module));
    await tester.tap(find.text('Relative Motion, Distance, and Displacement'));
    await tester.pumpAndSettle();
    expect(find.byType(SectionScreen), findsOneWidget);
    expect(find.text('Section Learning Objectives'), findsOneWidget);
  });

  testWidgets('a student under 18 is asked for a parent, and can carry on without one',
      (tester) async {
    late Widget app;
    await tester.runAsync(() async => app = await buildApp());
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
    expect(find.text('How old are you?'), findsOneWidget);
    await tester.tap(find.text('I am under 18'));
    await tester.pumpAndSettle();
    expect(find.text('Parent consent'), findsOneWidget);
    expect(find.textContaining('stay on this phone only'), findsOneWidget);
    await tester.ensureVisible(find.textContaining('Not now'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('Revise today'), findsOneWidget);
  });
}
