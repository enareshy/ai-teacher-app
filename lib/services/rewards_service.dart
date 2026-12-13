import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One finished class.
class ClassRecord {
  ClassRecord({required this.chapterId, required this.title, required this.right, required this.checks, required this.at});
  final String chapterId;
  final String title;

  /// Check questions answered right on the first try, out of [checks].
  final int right;
  final int checks;
  final int at;

  factory ClassRecord.fromJson(Map<String, dynamic> j) => ClassRecord(
        chapterId: j['c'] as String,
        title: (j['t'] ?? '') as String,
        right: j['r'] as int,
        checks: j['n'] as int,
        at: j['at'] as int,
      );

  Map<String, dynamic> toJson() => {'c': chapterId, 't': title, 'r': right, 'n': checks, 'at': at};
}

/// Stars and the daily streak, kept on this phone. Stars are only a score to
/// cheer the student on; there is nothing to buy with them.
class RewardsService extends ChangeNotifier {
  RewardsService({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  static const starPerCheck = 1;
  static const starsPerClass = 5;

  final DateTime Function() _clock;
  late SharedPreferences _p;
  int _stars = 0;
  final List<int> _starLog = []; // [at, stars, at, stars, ...] for the weekly report
  final Set<String> _days = {};
  final List<ClassRecord> _classes = [];

  int get stars => _stars;
  List<ClassRecord> get classes => List.unmodifiable(_classes);

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    _stars = _p.getInt('rewards.stars') ?? 0;
    _days.addAll(_p.getStringList('rewards.days') ?? const []);
    try {
      _starLog.addAll([for (final x in jsonDecode(_p.getString('rewards.log') ?? '[]') as List) x as int]);
      for (final c in jsonDecode(_p.getString('rewards.classes') ?? '[]') as List) {
        _classes.add(ClassRecord.fromJson(c as Map<String, dynamic>));
      }
    } catch (_) {
      _starLog.clear();
      _classes.clear();
    }
  }

  static String _key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _save() async {
    final days = _days.toList()..sort();
    if (days.length > 90) _days.removeAll(days.take(days.length - 90));
    if (_starLog.length > 1000) _starLog.removeRange(0, _starLog.length - 1000);
    if (_classes.length > 300) _classes.removeRange(0, _classes.length - 300);
    await _p.setInt('rewards.stars', _stars);
    await _p.setStringList('rewards.days', _days.toList());
    await _p.setString('rewards.log', jsonEncode(_starLog));
    await _p.setString('rewards.classes', jsonEncode([for (final c in _classes) c.toJson()]));
  }

  Future<void> addStars(int n) async {
    if (n <= 0) return;
    _stars += n;
    _starLog..add(_clock().millisecondsSinceEpoch)..add(n);
    _days.add(_key(_clock()));
    await _save();
    notifyListeners();
  }

  /// Records a finished class and gives its stars. Returns the stars given.
  Future<int> finishClass(String chapterId, String title, {required int right, required int checks}) async {
    _classes.add(ClassRecord(
        chapterId: chapterId, title: title, right: right, checks: checks, at: _clock().millisecondsSinceEpoch));
    await addStars(starsPerClass);
    return starsPerClass;
  }

  bool finishedClass(String chapterId) => _classes.any((c) => c.chapterId == chapterId);

  /// Days in a row, up to today, with any learning. Yesterday still counts
  /// so the streak doesn't look lost before the student has studied today.
  int get streak {
    var d = _clock();
    if (!_days.contains(_key(d))) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (_days.contains(_key(d))) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  bool get learnedToday => _days.contains(_key(_clock()));

  int _since(int days) => DateTime(_clock().year, _clock().month, _clock().day)
      .subtract(Duration(days: days - 1))
      .millisecondsSinceEpoch;

  /// Stars earned in the last [days] days, today included.
  int starsInLast(int days) {
    final from = _since(days);
    var n = 0;
    for (var i = 0; i + 1 < _starLog.length; i += 2) {
      if (_starLog[i] >= from) n += _starLog[i + 1];
    }
    return n;
  }

  List<ClassRecord> classesInLast(int days) {
    final from = _since(days);
    return [for (final c in _classes) if (c.at >= from) c];
  }

  /// How many of the last [days] days had any learning.
  int activeDaysInLast(int days) {
    var n = 0;
    for (var i = 0; i < days; i++) {
      if (_days.contains(_key(_clock().subtract(Duration(days: i))))) n++;
    }
    return n;
  }

  /// Everything saved here, for a backup on the teacher server.
  Map<String, dynamic> snapshot() => {
        'stars': _stars,
        'days': _days.toList(),
        'classes': [for (final c in _classes) c.toJson()],
      };
}
