import 'dart:io' show File;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../offline/offline_paths.dart';

/// Downloads a chapter PDF from NCERT's site and keeps a copy on the phone,
/// so a chapter opened once (or downloaded in a pack) can be read offline.
class PdfLoader {
  static Future<Uint8List> load(String url) async {
    await OfflinePaths.init();
    final path = OfflinePaths.pdf(url);
    final saved = OfflinePaths.existing(path);
    if (saved != null && saved.lengthSync() > 1000) return saved.readAsBytes();
    final res = await http
        .get(Uri.parse(url), headers: {'User-Agent': 'Mozilla/5.0 (Linux; Android) AITeacher/1.0'})
        .timeout(const Duration(seconds: 90));
    if (res.statusCode != 200 || res.bodyBytes.length < 1000) {
      throw Exception('NCERT returned ${res.statusCode}');
    }
    if (path != null) await OfflinePaths.writeBytes(path, res.bodyBytes);
    return res.bodyBytes;
  }

  /// True when this chapter's PDF is already on the phone.
  static bool isSaved(String url) => (OfflinePaths.existing(OfflinePaths.pdf(url))?.lengthSync() ?? 0) > 1000;

  /// The PDF's size from NCERT's site without downloading it, or null.
  static Future<int?> remoteSize(String url) async {
    try {
      final res = await http
          .head(Uri.parse(url), headers: {'User-Agent': 'Mozilla/5.0 (Linux; Android) AITeacher/1.0'})
          .timeout(const Duration(seconds: 15));
      return res.statusCode == 200 ? int.tryParse(res.headers['content-length'] ?? '') : null;
    } catch (_) {
      return null;
    }
  }

  static Future<int> savedSize(String url) async {
    final f = OfflinePaths.existing(OfflinePaths.pdf(url));
    return f == null ? 0 : File(f.path).length();
  }
}
