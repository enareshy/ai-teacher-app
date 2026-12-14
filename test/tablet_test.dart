import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ncert_learn/app_services.dart';
import 'package:ncert_learn/models/catalogue.dart';
import 'package:ncert_learn/offline/net_status.dart';
import 'package:ncert_learn/screens/chapter_screen.dart';
import 'package:ncert_learn/screens/home_screen.dart';
import 'package:ncert_learn/screens/subjects_screen.dart';
import 'package:ncert_learn/services/auth_service.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tablet layouts: a 10-inch tablet in landscape (1280 x 800) and portrait.
void main() {
  late Catalogue cat;
  late List<SingleChildWidget> providers;

  Future<void> start(WidgetTester tester, Size size) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_tts'),
          (call) async => 1,
        );
    SharedPreferences.setMockInitialValues({'voice.speak': false});
    await tester.runAsync(() async {
      providers = await startServices(
        auth: MockAuthService(),
        net: NetStatus.fixed(online: false),
      );
      cat = await Catalogue.load();
    });
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 3));
  }

  testWidgets('landscape tablet: the teacher sits beside the chapter', (
    tester,
  ) async {
    await start(tester, const Size(1280, 800));
    final r = cat.chapterById('10-jemh1-5')!;
    await tester.pumpWidget(
      MultiProvider(
        providers: providers,
        child: MaterialApp(home: ChapterScreen(chapterRef: r, initialTab: 1)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    // Four tabs on the left, the AI teacher's chat on the right.
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('Ask'), findsNothing);
    expect(find.byTooltip('Send'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  testWidgets('landscape tablet: home in two columns, subjects in a grid', (
    tester,
  ) async {
    await start(tester, const Size(1280, 800));
    await tester.pumpWidget(
      MultiProvider(
        providers: providers,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Which class are you in?'), findsOneWidget);
    final greeting = tester.getTopLeft(find.textContaining('Namaste'));
    final classes = tester.getTopLeft(find.text('Which class are you in?'));
    expect(classes.dx, greaterThan(greeting.dx + 400)); // right-hand column
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      MultiProvider(
        providers: providers,
        child: MaterialApp(
          home: SubjectsScreen(classLevel: cat.classLevel(10)!),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(GridView), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  testWidgets('portrait tablet: one readable column and five tabs', (
    tester,
  ) async {
    await start(tester, const Size(800, 1280));
    await tester.pumpWidget(
      MultiProvider(
        providers: providers,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    final r = cat.chapterById('10-jemh1-5')!;
    await tester.pumpWidget(
      MultiProvider(
        providers: providers,
        child: MaterialApp(home: ChapterScreen(chapterRef: r, initialTab: 4)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Ask'), findsOneWidget);
    expect(find.byTooltip('Send'), findsOneWidget);
    final input = tester.getSize(find.byType(TextField).last);
    expect(input.width, lessThanOrEqualTo(760)); // kept to a readable width
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  testWidgets('phone: the chapter keeps five tabs', (tester) async {
    await start(tester, const Size(400, 800));
    final r = cat.chapterById('10-jemh1-5')!;
    await tester.pumpWidget(
      MultiProvider(
        providers: providers,
        child: MaterialApp(home: ChapterScreen(chapterRef: r)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Ask'), findsOneWidget);
    expect(find.text('Read'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finish(tester);
  });
}
