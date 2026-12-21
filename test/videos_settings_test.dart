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
    // Any chapter that has no picked videos yet.
    final id = cat!.notes.keys.firstWhere((id) => cat.videos[id] == null && cat.chapterById(id) != null);
    final ref = cat.chapterById(id)!;
    late Widget app;
    await tester.runAsync(() async => app = await host(VideosTab(chapterRef: ref)));
    await tester.pumpWidget(app);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Videos for this chapter are picked by the AI teacher'), findsOneWidget);
  });

  testWidgets('searching with no teacher server shows matching picked videos and says why', (tester) async {
    final cat = await tester.runAsync(Catalogue.load);
    final ref = cat!.chapterById('10-jemh1-5')!;
    final first = cat.videos['10-jemh1-5']!.first;
    final word = first.title.split(RegExp(r'\s+')).firstWhere((w) => w.length > 4);
    late Widget app;
    await tester.runAsync(() async => app = await host(VideosTab(chapterRef: ref)));
    await tester.pumpWidget(app);
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), word);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Lessons already in the app that match'), findsOneWidget);
    expect(find.byType(VideoTile), findsWidgets);
    await tester.tap(find.byTooltip('Back to picked videos'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Lessons already in the app'), findsNothing);
  });

  testWidgets('searching with no server also finds lessons from other chapters of the subject', (tester) async {
    final cat = await tester.runAsync(Catalogue.load);
    final ref = cat!.chapterById('10-jemh1-5')!;
    final here = {for (final v in cat.videos['10-jemh1-5']!) v.youtubeId};
    final other = cat.videos['10-jemh1-8']!.first;
    expect(here.contains(other.youtubeId), isFalse);
    late Widget app;
    await tester.runAsync(() async => app = await host(VideosTab(chapterRef: ref)));
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.enterText(find.byType(TextField), other.title);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(VideoTile), matching: find.text(other.title)), findsOneWidget);
  });

  testWidgets('a search with no match and no server says so plainly', (tester) async {
    final cat = await tester.runAsync(Catalogue.load);
    final ref = cat!.chapterById('10-jemh1-5')!;
    late Widget app;
    await tester.runAsync(() async => app = await host(VideosTab(chapterRef: ref)));
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'zzqqxx');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.textContaining('No lessons in the app match'), findsOneWidget);
    expect(find.text('Back to picked videos'), findsOneWidget);
  });

  testWidgets('a video tagged with an idea says which idea it explains', (tester) async {
    final cat = await tester.runAsync(Catalogue.load);
    final ref = cat!.chapterById('10-jemh1-5')!;
    final notes = cat.notes['10-jemh1-5']!;
    final v = VideoItem(youtubeId: 'abcdefghijk', title: 'A lesson', channel: 'Teacher', minutes: 12, idea: 0);
    late Widget app;
    await tester.runAsync(() async => app = await host(VideoTiles(videos: [v], chapterRef: ref)));
    await tester.pumpWidget(app);
    await tester.pump();
    expect(find.text('Explains: ${notes.label(0)}'), findsOneWidget);
    expect(find.text('12 min'), findsOneWidget);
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
