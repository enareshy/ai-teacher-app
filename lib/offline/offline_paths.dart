import 'dart:io' show Directory, File;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';

/// Where downloaded books, pictures and ready answers are kept on the phone.
/// On the web (and in tests) there is no folder, and small items go into
/// the browser's storage instead.
class OfflinePaths {
  static String? _root;
  static bool _ready = false;

  static Future<void> init() async {
    if (_ready) return;
    _ready = true;
    if (kIsWeb) return;
    try {
      _root = (await getApplicationSupportDirectory()).path;
    } catch (_) {
      _root = null; // tests and unsupported platforms
    }
  }

  /// Lets tests use a temporary folder.
  static void setRootForTests(String? path) {
    _root = path;
    _ready = true;
  }

  /// The app's own folder, or null where files can't be kept.
  static String? get root => _root;

  static String? pdf(String url) =>
      _root == null ? null : '$_root/pdfs/${Uri.parse(url).pathSegments.last}';

  static String? staxPage(String repo, String module) =>
      _root == null ? null : '$_root/openstax/$repo/$module.cnxml';

  /// A picture from an OpenStax book, kept by its book folder and file name.
  static String? staxMedia(String url) {
    if (_root == null) return null;
    final seg = Uri.parse(url).pathSegments;
    // .../openstax/<repo>/main/media/<name>
    final repo = seg.length > 4 ? seg[1] : 'misc';
    return '$_root/openstax/$repo/media/${seg.last}';
  }

  static String? answers(String chapterId) => _root == null ? null : '$_root/answers/$chapterId.json';

  static String? outbox(String id) => _root == null ? null : '$_root/outbox/$id.img';

  /// A saved file, if it is there and not empty.
  static File? existing(String? path) {
    if (path == null) return null;
    final f = File(path);
    try {
      return f.existsSync() && f.lengthSync() > 0 ? f : null;
    } catch (_) {
      return null;
    }
  }

  static Future<File> writeBytes(String path, List<int> bytes) async {
    final f = File(path);
    await Directory(f.parent.path).create(recursive: true);
    return f.writeAsBytes(bytes, flush: true);
  }

  static Future<int> sizeOf(String? path) async {
    if (path == null) return 0;
    try {
      final f = File(path);
      return await f.exists() ? await f.length() : 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> delete(String? path) async {
    if (path == null) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  /// Deletes every downloaded and saved file (used by Delete my account).
  static Future<void> deleteAll() async {
    if (_root == null) return;
    try {
      final d = Directory(_root!);
      if (await d.exists()) await d.delete(recursive: true);
      await Directory(_root!).create(recursive: true);
    } catch (_) {}
  }
}
