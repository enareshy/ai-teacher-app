import 'dart:convert';
import 'dart:io' show File;

import 'package:shared_preferences/shared_preferences.dart';

import 'answer_matcher.dart';
import 'offline_paths.dart';

/// Ready-made teacher answers that came with a download pack, one set per
/// chapter. Kept as files on the phone (browser storage on the web).
class AnswerStore {
  AnswerStore(this._p);
  final SharedPreferences _p;
  final Map<String, List<ReadyAnswer>> _memo = {};

  String _key(String id) => 'answers.$id';

  Future<void> save(String chapterId, List<ReadyAnswer> answers, {bool mock = false}) async {
    final text = jsonEncode({'mock': mock, 'answers': [for (final a in answers) a.toJson()]});
    final path = OfflinePaths.answers(chapterId);
    if (path != null) {
      await OfflinePaths.writeBytes(path, utf8.encode(text));
    } else {
      await _p.setString(_key(chapterId), text);
    }
    _memo[chapterId] = answers;
  }

  Future<List<ReadyAnswer>> load(String chapterId) async {
    final hit = _memo[chapterId];
    if (hit != null) return hit;
    String? text;
    final f = OfflinePaths.existing(OfflinePaths.answers(chapterId));
    if (f != null) {
      text = await File(f.path).readAsString();
    } else {
      text = _p.getString(_key(chapterId));
    }
    var out = <ReadyAnswer>[];
    if (text != null) {
      try {
        final j = jsonDecode(text) as Map<String, dynamic>;
        out = [for (final a in (j['answers'] as List? ?? const [])) ?ReadyAnswer.tryParse(a)];
      } catch (_) {}
    }
    _memo[chapterId] = out;
    return out;
  }

  Future<bool> has(String chapterId) async => (await load(chapterId)).isNotEmpty;

  Future<int> sizeOf(String chapterId) async {
    final path = OfflinePaths.answers(chapterId);
    if (path != null) return OfflinePaths.sizeOf(path);
    return (_p.getString(_key(chapterId)) ?? '').length;
  }

  Future<void> delete(String chapterId) async {
    _memo.remove(chapterId);
    await OfflinePaths.delete(OfflinePaths.answers(chapterId));
    await _p.remove(_key(chapterId));
  }
}
