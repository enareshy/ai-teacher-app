import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ncert_learn/app_services.dart';
import 'package:ncert_learn/models/catalogue.dart';
import 'package:ncert_learn/offline/net_status.dart';
import 'package:ncert_learn/screens/settings_screen.dart';
import 'package:ncert_learn/services/auth_service.dart';
import 'package:ncert_learn/widgets/videos_tab.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Widget> host(Widget child, {bool online = true}) async {
  SharedPreferences.setMockInitialValues({});
  return MultiProvider(
    providers: await startServices(auth: MockAuthService(), net: NetStatus.fixed(online: online)),
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('picked videos show as tiles with their titles, and nothing else', (tester) async {
    final cat = await tester.runAsync(Catalogue.load);
    final ref = cat!.chapterById('10-jemh1-5')!;
    final videos = cat.videos['10-jemh1-5']!;
    late Widget app;
    await tester.runAsync(() async => app = await host(VideosTab(chapterRef: ref)));
    await tester.pumpWidget(app);
    await tester.pump();
    expect(find.byType(VideoTile), findsNWidgets(videos.length.clamp(1, 3)));
    expect(find.text(videos.first.title), findsOneWidget);
    expect(find.text('Find more videos'), findsNothing);
    expect(find.text('Start class'), findsNothing);
  });

  testWidgets('a chapter with no picked videos says videos need the AI teacher in a test build', (tester) async {
    final cat = await tester.runAsync(Catalogue.load);
    final ref = cat!.chapterById('10-jesc1-1')!;
    expect(cat.videos['10-jesc1-1'], isNull);
    late Widget app;
    await tester.runAsync(() async => app = await host(VideosTab(chapterRef: ref)));
    await tester.pumpWidget(app);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Videos for this chapter are picked by the AI teacher'), findsOneWidget);
  });

  testWidgets('settings lists the AI accounts, privacy and delete my account', (tester) async {
    late Widget app;
    await tester.runAsync(() async => app = await host(const SettingsScreen()));
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    expect(find.text('Link Claude, ChatGPT, Gemini or Grok'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Delete my account'), 200);
    expect(find.text('Delete my account'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Link Claude, ChatGPT, Gemini or Grok'), -200);
    await tester.tap(find.text('Link Claude, ChatGPT, Gemini or Grok'));
    await tester.pumpAndSettle();
    for (final name in ['Link Claude', 'Link ChatGPT', 'Link Gemini', 'Link Grok']) {
      await tester.scrollUntilVisible(find.text(name), 200, scrollable: find.byType(Scrollable).last);
      expect(find.text(name), findsOneWidget);
    }
  });

  testWidgets('profile saves the name and school', (tester) async {
    late Widget app;
    await tester.runAsync(() async => app = await host(const ProfileScreen()));
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Asha');
    await tester.enterText(find.widgetWithText(TextField, 'School (optional)'), 'KV Hebbal');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Profile saved'), findsOneWidget);
  });
}
