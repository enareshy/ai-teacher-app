import 'dart:io' show File;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import '../config.dart';
import '../offline/offline_paths.dart';

/// Gets a chapter PDF and keeps a copy on the phone, so a chapter opened once
/// (or downloaded in a pack) can be read offline.
///
/// Where the pages come from, in order:
/// 1. the copy already saved on the phone;
/// 2. a copy inside the app (assets/books/), for sample chapters that must work
///    with no internet at all;
/// 3. NCERT's site. NCERT's certificate comes from a newer Let's Encrypt root
///    that most Android phones don't trust yet, so when HTTPS fails the same
///    file is read over plain HTTP, and only a real PDF is accepted;
/// 4. the teacher server, when the build names one (it fetches from NCERT).
class PdfLoader {
  static const _ua = {'User-Agent': 'Mozilla/5.0 (Linux; Android) AITeacher/1.0'};

  static String fileName(String url) => Uri.parse(url).pathSegments.last;

  /// The addresses to try for [url], best first.
  static List<Uri> sources(String url) {
    final u = Uri.parse(url);
    return [
      u,
      if (u.scheme == 'https' && u.host == 'ncert.nic.in') u.replace(scheme: 'http'),
      if (AppConfig.backendConfigured)
        Uri.parse('${AppConfig.backendUrl}/api/book/${fileName(url)}'),
    ];
  }

  /// A whole PDF: it starts with %PDF and its end marker %%EOF is near the
  /// end. A download cut short (NCERT's site is often slow) has no end marker,
  /// and the reader can't open it.
  static bool looksLikePdf(List<int> b) =>
      b.length > 1000 && b[0] == 0x25 && b[1] == 0x50 && b[2] == 0x44 && b[3] == 0x46 && _hasEnd(b); // %PDF

  static bool _hasEnd(List<int> b) {
    const eof = [0x25, 0x25, 0x45, 0x4F, 0x46]; // %%EOF
    final from = b.length > 2048 ? b.length - 2048 : 0;
    for (var i = b.length - eof.length; i >= from; i--) {
      var ok = true;
      for (var j = 0; j < eof.length && ok; j++) {
        ok = b[i + j] == eof[j];
      }
      if (ok) return true;
    }
    return false;
  }

  /// The copy that ships inside the app, or null.
  static Future<Uint8List?> bundled(String url) async {
    try {
      final data = await rootBundle.load('assets/books/${fileName(url)}');
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      return looksLikePdf(bytes) ? bytes : null;
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List> load(String url) async {
    await OfflinePaths.init();
    final path = OfflinePaths.pdf(url);
    final saved = OfflinePaths.existing(path);
    if (saved != null && saved.lengthSync() > 1000) {
      final bytes = await saved.readAsBytes();
      if (looksLikePdf(bytes)) return bytes;
      // A copy cut short by an earlier slow download: fetch it again.
      try {
        await saved.delete();
      } catch (_) {}
    }
    final inApp = await bundled(url);
    if (inApp != null) {
      if (path != null) await OfflinePaths.writeBytes(path, inApp);
      return inApp;
    }
    Object? last;
    for (final src in sources(url)) {
      try {
        final headers = {
          ..._ua,
          if (src.path.startsWith('/api/') && AppConfig.appToken.isNotEmpty) 'X-App-Token': AppConfig.appToken,
        };
        final res = await http.get(src, headers: headers).timeout(const Duration(seconds: 45));
        if (res.statusCode != 200 || !looksLikePdf(res.bodyBytes)) {
          last = Exception('${src.host} returned ${res.statusCode}');
          continue;
        }
        if (path != null) await OfflinePaths.writeBytes(path, res.bodyBytes);
        return res.bodyBytes;
      } catch (e) {
        last = e;
      }
    }
    throw last ?? Exception('No source for this PDF');
  }

  /// True when this chapter's PDF is already on the phone.
  static bool isSaved(String url) => (OfflinePaths.existing(OfflinePaths.pdf(url))?.lengthSync() ?? 0) > 1000;

  /// The PDF's size without downloading it, or null.
  static Future<int?> remoteSize(String url) async {
    final inApp = await bundled(url);
    if (inApp != null) return inApp.length;
    for (final src in sources(url).take(2)) {
      try {
        final res = await http.head(src, headers: _ua).timeout(const Duration(seconds: 15));
        if (res.statusCode == 200) return int.tryParse(res.headers['content-length'] ?? '');
      } catch (_) {}
    }
    return null;
  }

  static Future<int> savedSize(String url) async {
    final f = OfflinePaths.existing(OfflinePaths.pdf(url));
    return f == null ? 0 : File(f.path).length();
  }
}
