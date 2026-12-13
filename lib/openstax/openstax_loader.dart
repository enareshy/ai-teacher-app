import 'dart:io' show File;

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import '../models/catalogue.dart';
import '../offline/offline_paths.dart';
import 'cnxml.dart';

/// Loads one page of an OpenStax book. It looks in this order:
/// 1. pages bundled with the app (a few sample chapters, so they work offline),
/// 2. a copy saved on the phone the last time the page was opened,
/// 3. OpenStax's public source files on GitHub, then saves a copy.
class OpenStaxLoader {
  static final Map<String, CnxmlPage> _memo = {};

  static String sourceUrl(String repo, String module) =>
      'https://raw.githubusercontent.com/openstax/$repo/main/modules/$module/index.cnxml';

  static Future<CnxmlPage> page(Book book, String module) async {
    final repo = book.repo!;
    final key = '$repo/$module';
    final hit = _memo[key];
    if (hit != null) return hit;
    final src = await _source(repo, module);
    final page = parseCnxml(src, repo: repo);
    _memo[key] = page;
    return page;
  }

  static Future<String> _source(String repo, String module) async {
    try {
      return await rootBundle.loadString('assets/stem/$module.cnxml');
    } catch (_) {
      // Not bundled; carry on.
    }
    await OfflinePaths.init();
    final path = OfflinePaths.staxPage(repo, module);
    final saved = OfflinePaths.existing(path);
    if (saved != null && saved.lengthSync() > 200) return File(saved.path).readAsString();
    final res = await http.get(Uri.parse(sourceUrl(repo, module))).timeout(const Duration(seconds: 40));
    final body = res.body;
    if (res.statusCode != 200 || !body.contains('<document')) {
      throw Exception('OpenStax page not available (${res.statusCode})');
    }
    if (path != null) await OfflinePaths.writeBytes(path, res.bodyBytes);
    return body;
  }

  /// True when the page is bundled with the app or saved on the phone.
  static Future<bool> isSaved(String repo, String module) async {
    if (OfflinePaths.existing(OfflinePaths.staxPage(repo, module)) != null) return true;
    try {
      await rootBundle.loadString('assets/stem/$module.cnxml');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Saves one picture of a book page on the phone. Returns its size.
  static Future<int> savePicture(String url) async {
    final path = OfflinePaths.staxMedia(url);
    if (path == null) return 0;
    final saved = OfflinePaths.existing(path);
    if (saved != null) return saved.lengthSync();
    final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 40));
    if (res.statusCode != 200) throw Exception('Picture not available (${res.statusCode})');
    await OfflinePaths.writeBytes(path, res.bodyBytes);
    return res.bodyBytes.length;
  }

  /// The addresses of every picture on a page.
  static List<String> pictures(CnxmlPage page) {
    final out = <String>{};
    void inl(List<CInline> xs) {
      for (final x in xs) {
        if (x is CImageInline) out.add(x.url);
      }
    }
    void walk(List<CBlock> bs) {
      for (final b in bs) {
        switch (b) {
          case CImage i:
            out.add(i.url);
            inl(i.caption);
          case CPara p:
            inl(p.inlines);
          case CList l:
            for (final it in l.items) {
              walk(it);
            }
          case CNote n:
            walk(n.blocks);
          case CExercise e:
            walk(e.problem);
            walk(e.solution);
          case CTable t:
            for (final row in t.rows) {
              for (final cell in row) {
                inl(cell);
              }
            }
          default:
            break;
        }
      }
    }
    walk(page.blocks);
    return out.toList();
  }
}
