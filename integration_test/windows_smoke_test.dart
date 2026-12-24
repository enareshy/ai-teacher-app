// Runs the real app on a Windows machine (GitHub's Windows runner) and prints
// what works and what doesn't. Run with:
//   flutter test integration_test/windows_smoke_test.dart -d windows
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ncert_learn/app_services.dart';
import 'package:ncert_learn/models/catalogue.dart';
import 'package:ncert_learn/offline/net_status.dart';
import 'package:ncert_learn/offline/offline_paths.dart';
import 'package:ncert_learn/play/chapter_map.dart';
import 'package:ncert_learn/screens/chapter_screen.dart';
import 'package:ncert_learn/services/auth_service.dart';
import 'package:ncert_learn/services/pdf_loader.dart';
import 'package:ncert_learn/theme.dart';
import 'package:ncert_learn/widgets/celebrations.dart';
import 'package:pdfx/pdfx.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Prints a line and also keeps it in diag.txt in the checkout, so the build
/// log can show it even when the test runner hides the app's output.
void diag(String s) {
  // ignore: avoid_print
  print('DIAG $s');
  final root = Platform.environment['GITHUB_WORKSPACE'];
  if (root != null) {
    File('$root/diag.txt').writeAsStringSync('DIAG $s\n', mode: FileMode.append, flush: true);
  }
}

Future<void> step(String name, Future<Object?> Function() f) async {
  try {
    final r = await f();
    diag('OK   $name${r == null ? '' : ': $r'}');
  } catch (e) {
    diag('FAIL $name: $e');
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const pdf = 'https://ncert.nic.in/textbook/pdf/jemh101.pdf';

  testWidgets('plugins and network on this computer', (tester) async {
    await tester.runAsync(() async {
      await step('network status', () async {
        final n = NetStatus();
        await n.init();
        return 'online=${n.online}';
      });
      await step('NCERT over https', () async {
        final r = await http.get(Uri.parse(pdf)).timeout(const Duration(seconds: 60));
        return '${r.statusCode} ${r.bodyBytes.length} bytes';
      });
      await step('NCERT over http', () async {
        final r = await http.get(Uri.parse(pdf.replaceFirst('https', 'http'))).timeout(const Duration(seconds: 60));
        return '${r.statusCode} ${r.bodyBytes.length} bytes';
      });
      await step('video picture', () async {
        final r = await http.get(Uri.parse('https://i.ytimg.com/vi/leEAUU6MW_w/mqdefault.jpg'));
        return '${r.statusCode}';
      });
      await step('saved settings', () async {
        final p = await SharedPreferences.getInstance();
        await p.setString('smoke', 'ok');
        return p.getString('smoke');
      });
      for (final f in ['jemh101', 'jesc101', 'jemh102', 'jemh101']) {
        final pdf = 'https://ncert.nic.in/textbook/pdf/$f.pdf';
        await step('chapter PDF $f load and render', () async {
          final bytes = await PdfLoader.load(pdf);
          final saved = OfflinePaths.existing(OfflinePaths.pdf(pdf));
          diag('saved copy: ${saved?.path} ${saved?.lengthSync()}');
          final doc = saved != null ? await PdfDocument.openFile(saved.path) : await PdfDocument.openData(bytes);
          final page = await doc.getPage(1);
          final img = await page.render(width: page.width, height: page.height, format: PdfPageImageFormat.png);
          await page.close();
          final pages = doc.pagesCount;
          await doc.close();
          return '${bytes.length} bytes, $pages pages, page 1 picture ${img?.bytes.length} bytes';
        });
      }
    });
  });

  testWidgets('chapter screen: read, notes, videos, practice, ask', (tester) async {
    late List<SingleChildWidget> providers;
    late Catalogue cat;
    await tester.runAsync(() async {
      providers = await startServices(auth: MockAuthService());
      cat = await Catalogue.load();
    });
    final r = cat.chapterById('10-jemh1-1')!;
    await tester.pumpWidget(MultiProvider(
      providers: providers,
      child: MaterialApp(theme: buildTheme(Brightness.light), home: ChapterScreen(chapterRef: r)),
    ));
    String seen() => tester.allWidgets.whereType<Text>().map((t) => t.data ?? '').where((s) => s.isNotEmpty).take(60).join(' | ');

    // Read tab: wait up to 90 seconds for the pages.
    var ok = false;
    for (var i = 0; i < 180 && !ok; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
      await tester.pump();
      ok = find.textContaining('Page 1 of').evaluate().isNotEmpty || find.textContaining('Could not').evaluate().isNotEmpty ||
          find.textContaining('could not').evaluate().isNotEmpty;
    }
    diag('READ TAB: ${seen()}');
    for (final tab in ['Notes', 'Videos', 'Practice', 'Ask']) {
      final f = find.text(tab);
      if (f.evaluate().isEmpty) {
        diag('TAB $tab not found');
        continue;
      }
      await tester.tap(f.first);
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
        await tester.pump();
      }
      diag('$tab TAB: ${seen()}');
    }
    // Ask a question that has a ready answer, and one that doesn't.
    for (final q in ['What is a prime number?', 'Why is the sky blue?']) {
      final box = find.byType(TextField);
      if (box.evaluate().isEmpty) {
        diag('ASK no question box');
        break;
      }
      await tester.enterText(box.last, q);
      await tester.tap(find.byTooltip('Send').last);
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
        await tester.pump();
      }
      await tester.pump(const Duration(seconds: 1));
      final chat = tester.widgetList<EditableText>(find.byType(EditableText)).map((t) => t.controller.text);
      diag('ASK "$q": ${chat.where((t) => t.isNotEmpty).toList().reversed.take(2).join(' | ')}');
    }
    final err = tester.takeException();
    if (err != null) diag('EXCEPTION $err');
  });

  testWidgets('notes: cards, mind map, listen and quick win', (tester) async {
    late List<SingleChildWidget> providers;
    late Catalogue cat;
    await tester.runAsync(() async {
      providers = await startServices(auth: MockAuthService());
      cat = await Catalogue.load();
    });
    final r = cat.chapterById('10-jemh1-1')!;
    await tester.pumpWidget(MultiProvider(
      providers: providers,
      child: MaterialApp(
        theme: buildTheme(Brightness.light),
        builder: (context, child) => CelebrationHost(child: child!),
        home: ChapterScreen(chapterRef: r, initialTab: 1),
      ),
    ));
    String seen() => tester.allWidgets.whereType<Text>().map((t) => t.data ?? '').where((s) => s.isNotEmpty).take(40).join(' | ');
    Future<void> wait(int halfSeconds) async {
      for (var i = 0; i < halfSeconds; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(Finder f, String what) async {
      if (f.evaluate().isEmpty) {
        diag('NOTES no $what');
        return;
      }
      await tester.tap(f.first);
      await wait(3);
    }

    await wait(4);
    diag('NOTES CARDS: ${seen()}');
    await tap(find.byTooltip('Next card'), 'next card button');
    await tap(find.text('Got it'), 'Got it button');
    diag('NOTES AFTER GOT IT: ${seen()}');
    await wait(10);
    await tap(find.text('Mind map'), 'Mind map button');
    diag('NOTES MIND MAP: ${seen()}');
    await tap(find.text('Listen'), 'Listen button');
    await wait(12);
    diag('NOTES LISTENING: ${seen()}');
    await tap(find.text('Stop'), 'Stop button');
    await tap(find.text('Mind map'), 'Mind map button');
    await tap(find.text('Quick win'), 'Quick win button');
    diag('NOTES QUICK WIN: ${seen()}');
    final err = tester.takeException();
    if (err != null) diag('NOTES EXCEPTION $err');

    // Chapters whose notes and questions were written into the app (Class 10 core, Class 11-12 science and maths).
    for (final id in ['10-jesc1-11', '10-jess2-3', '12-leph1-1', '11-kebo1-8']) {
      await tester.pumpWidget(MultiProvider(
        providers: providers,
        child: MaterialApp(
          key: ValueKey(id),
          theme: buildTheme(Brightness.light),
          home: ChapterScreen(chapterRef: cat.chapterById(id)!, initialTab: 1),
        ),
      ));
      await wait(4);
      diag('NOTES $id: ${seen()}');
      await tap(find.text('Mind map'), 'Mind map button');
      await tap(find.text('Quick win'), 'Quick win button');
      diag('QUICK WIN $id: ${seen()}');
    }
    final err2 = tester.takeException();
    if (err2 != null) diag('NOTES EXCEPTION $err2');
  });
  testWidgets('play lessons: story, video and first game', (tester) async {
    late List<SingleChildWidget> providers;
    late Catalogue cat;
    await tester.runAsync(() async {
      providers = await startServices(auth: MockAuthService());
      cat = await Catalogue.load();
    });
    String seen() => tester.allWidgets.whereType<Text>().map((t) => t.data ?? '').where((s) => s.isNotEmpty).take(40).join(' | ');
    Future<void> wait(int halfSeconds) async {
      for (var i = 0; i < halfSeconds; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    for (final id in ['10-jemh1-1', '10-jesc1-1', '10-jess2-1']) {
      await tester.pumpWidget(MultiProvider(
        providers: providers,
        child: MaterialApp(
          key: ValueKey('play$id'),
          theme: buildTheme(Brightness.light),
          home: ChapterScreen(chapterRef: cat.chapterById(id)!),
        ),
      ));
      await wait(4);
      diag('PLAY $id MAP: ${seen()}');
      final start = find.text('Start the game');
      if (start.evaluate().isEmpty) {
        diag('PLAY $id no Start button');
        continue;
      }
      await tester.tap(start.first);
      await wait(16);
      diag('PLAY $id VIDEO: ${seen()}');
      final play = find.textContaining('Play the ');
      if (play.evaluate().isNotEmpty) {
        await tester.tap(play.first);
        await wait(3);
        diag('PLAY $id GAME: ${seen()}');
      } else {
        diag('PLAY $id no game button');
      }
      final err = tester.takeException();
      if (err != null) diag('PLAY $id EXCEPTION $err');
    }
  });

  testWidgets('chapter map and boss battle', (tester) async {
    late List<SingleChildWidget> providers;
    late Catalogue cat;
    await tester.runAsync(() async {
      providers = await startServices(auth: MockAuthService());
      cat = await Catalogue.load();
    });
    String seen() => tester.allWidgets.whereType<Text>().map((t) => t.data ?? '').where((s) => s.isNotEmpty).take(40).join(' | ');
    Future<void> wait(int halfSeconds) async {
      for (var i = 0; i < halfSeconds; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    final ten = cat.classes.firstWhere((c) => c.number == 10);
    final science = ten.subjects.firstWhere((s) => s.name == 'Science');
    await tester.pumpWidget(MultiProvider(
      providers: providers,
      child: MaterialApp(
        key: const ValueKey('map'),
        theme: buildTheme(Brightness.light),
        home: ChapterMapScreen(classNo: 10, subject: science),
      ),
    ));
    await wait(3);
    diag('MAP: ${seen()}');
    final first = science.books.first.chapters.first.id;
    final world = find.byKey(ValueKey('world-$first'));
    if (world.evaluate().isEmpty) {
      diag('MAP no first world');
      return;
    }
    await tester.tap(world);
    await wait(2);
    diag('MAP SHEET: ${seen()}');
    final fight = find.text('Fight the boss');
    if (fight.evaluate().isEmpty) {
      diag('MAP no Fight button');
      return;
    }
    await tester.tap(fight);
    await wait(2);
    await tester.tap(find.text('Start the battle'));
    await wait(2);
    diag('BOSS: ${seen()}');
    final err = tester.takeException();
    if (err != null) diag('MAP EXCEPTION $err');
  });
}
