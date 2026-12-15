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
import 'package:ncert_learn/screens/chapter_screen.dart';
import 'package:ncert_learn/services/auth_service.dart';
import 'package:ncert_learn/services/pdf_loader.dart';
import 'package:ncert_learn/theme.dart';
import 'package:pdfx/pdfx.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

void diag(String s) => stdout.writeln('DIAG $s');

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
      await step('chapter PDF load and render', () async {
        final bytes = await PdfLoader.load(pdf);
        final doc = await PdfDocument.openData(bytes);
        final page = await doc.getPage(1);
        final img = await page.render(width: page.width, height: page.height, format: PdfPageImageFormat.png);
        await page.close();
        return '${bytes.length} bytes, ${doc.pagesCount} pages, page 1 picture ${img?.bytes.length} bytes';
      });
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
    String seen() => tester.allWidgets.whereType<Text>().map((t) => t.data ?? '').where((s) => s.isNotEmpty).take(40).join(' | ');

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
    final err = tester.takeException();
    if (err != null) diag('EXCEPTION $err');
  });
}
