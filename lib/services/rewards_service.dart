import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:shared_preferences/shared_preferences.dart';

import 'achievements.dart';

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

/// Stars, the daily streak, levels, badges and what was learned in Notes,
/// kept on this phone. Stars are only a score to cheer the student on: there
/// is nothing to buy with them, and no leaderboard. Students only ever compare
/// with their own past selves.
class RewardsService extends ChangeNotifier {
  RewardsService({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  static const starPerCheck = 1;
  static const starsPerClass = 5;
  static const starPerIdea = 1;
  static const starsPerListen = 2;

  /// Stars a day that count as the daily goal.
  static const dailyGoal = 10;

  final DateTime Function() _clock;
  late SharedPreferences _p;
  int _stars = 0;
  final List<int> _starLog = []; // [at, stars, at, stars, ...] for the weekly report
  final Set<String> _days = {};
  final List<ClassRecord> _classes = [];
  final Map<String, Set<int>> _ideas = {}; // chapter id -> learned idea numbers
  final Map<String, int> _ideaCounts = {}; // chapter id -> how many ideas it has
  final Map<String, String> _quickWinDay = {}; // chapter id -> day stars were last given
  final Map<String, int> _quickWinBest = {};
  final Set<String> _listened = {};
  final Set<String> _goalDays = {};
  int _cardsSeen = 0;
  final Map<String, BossRecord> _bosses = {}; // chapter id -> boss battle results
  final Map<String, int> _badges = {}; // badge id -> when earned
  final List<Celebration> _toCelebrate = [];

  int get stars => _stars;
  Level get level => Level.of(_stars);
  Map<String, int> get badges => Map.unmodifiable(_badges);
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
    try {
      final g = jsonDecode(_p.getString('rewards.game') ?? '{}') as Map<String, dynamic>;
      (g['ideas'] as Map<String, dynamic>? ?? const {})
          .forEach((k, v) => _ideas[k] = {for (final i in v as List) i as int});
      (g['ideaCounts'] as Map<String, dynamic>? ?? const {}).forEach((k, v) => _ideaCounts[k] = v as int);
      (g['qwDay'] as Map<String, dynamic>? ?? const {}).forEach((k, v) => _quickWinDay[k] = v as String);
      (g['qwBest'] as Map<String, dynamic>? ?? const {}).forEach((k, v) => _quickWinBest[k] = v as int);
      _listened.addAll([for (final x in g['listened'] as List? ?? const []) x as String]);
      _goalDays.addAll([for (final x in g['goalDays'] as List? ?? const []) x as String]);
      _cardsSeen = (g['cards'] as int?) ?? 0;
      (g['bosses'] as Map<String, dynamic>? ?? const {})
          .forEach((k, v) => _bosses[k] = BossRecord.fromJson(v as Map<String, dynamic>));
      (g['badges'] as Map<String, dynamic>? ?? const {}).forEach((k, v) => _badges[k] = v as int);
    } catch (_) {}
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
    await _p.setString(
        'rewards.game',
        jsonEncode({
          'ideas': {for (final e in _ideas.entries) e.key: e.value.toList()},
          'ideaCounts': _ideaCounts,
          'qwDay': _quickWinDay,
          'qwBest': _quickWinBest,
          'listened': _listened.toList(),
          'goalDays': _goalDays.toList(),
          'cards': _cardsSeen,
          'bosses': {for (final e in _bosses.entries) e.key: e.value.toJson()},
          'badges': _badges,
        }));
  }

  Future<void> addStars(int n) async {
    if (n <= 0) return;
    final before = level;
    _stars += n;
    _starLog..add(_clock().millisecondsSinceEpoch)..add(n);
    _days.add(_key(_clock()));
    final after = level;
    if (after.number > before.number) {
      _toCelebrate.add(Celebration(
          title: 'Level ${after.number}: ${after.name}',
          message: 'You reached a new level with $_stars stars. Keep going!',
          icon: Icons.trending_up));
    }
    if (starsToday >= dailyGoal && _goalDays.add(_key(_clock()))) {
      _toCelebrate.add(const Celebration(
          title: 'Daily goal reached',
          message: 'You earned $dailyGoal stars today. Well done!',
          icon: Icons.flag));
    }
    _checkBadges();
    await _save();
    notifyListeners();
  }

  int get starsToday => starsInLast(1);

  /// Celebrations waiting to be shown, oldest first. Taking them clears them.
  List<Celebration> takeCelebrations() {
    final out = List<Celebration>.from(_toCelebrate);
    _toCelebrate.clear();
    return out;
  }

  bool get hasCelebrations => _toCelebrate.isNotEmpty;

  BadgeFacts get facts => BadgeFacts(
        stars: _stars,
        streak: streak,
        classes: _classes.map((c) => c.chapterId).toSet().length,
        chaptersAllIdeas: _ideas.entries
            .where((e) => (_ideaCounts[e.key] ?? 0) > 0 && e.value.length >= _ideaCounts[e.key]!)
            .length,
        perfectQuickWins: _quickWinBest.values.where((v) => v >= 3).length,
        listened: _listened.length,
        dailyGoalDays: _goalDays.length,
        cardsSeen: _cardsSeen,
        bossWins: _bosses.values.where((b) => b.wins > 0).length,
        flawlessBosses: _bosses.values.where((b) => b.bestHearts >= BossRecord.fullHearts).length,
      );

  void _checkBadges() {
    final f = facts;
    for (final b in Award.all) {
      if (!_badges.containsKey(b.id) && b.test(f)) {
        _badges[b.id] = _clock().millisecondsSinceEpoch;
        _toCelebrate.add(Celebration(title: 'New badge: ${b.title}', message: b.how, icon: b.icon));
      }
    }
  }

  Future<void> _changed() async {
    _checkBadges();
    await _save();
    notifyListeners();
  }

  // Notes: cards, ideas, listening and the quick win.

  Set<int> learnedIdeas(String chapterId) => Set.unmodifiable(_ideas[chapterId] ?? const <int>{});

  /// How many key ideas a chapter has, once its notes were opened (0 before).
  int ideaCount(String chapterId) => _ideaCounts[chapterId] ?? 0;

  bool allIdeasLearned(String chapterId, int count) => count > 0 && (_ideas[chapterId]?.length ?? 0) >= count;

  /// Marks key idea [index] of a chapter with [count] ideas as learned.
  /// Returns the stars given: one the first time, none after that.
  Future<int> learnIdea(String chapterId, int index, int count) async {
    _ideaCounts[chapterId] = count;
    final set = _ideas.putIfAbsent(chapterId, () => <int>{});
    if (!set.add(index)) return 0;
    if (set.length >= count) {
      _toCelebrate.add(const Celebration(
          title: 'Mind map complete',
          message: 'You learned every key idea in this chapter.',
          icon: Icons.hub));
    }
    await addStars(starPerIdea);
    return starPerIdea;
  }

  /// Counts a note card seen (for the Card flipper badge).
  Future<void> sawCard() async {
    _cardsSeen++;
    if (_cardsSeen <= 10) await _changed();
  }

  /// The notes were read aloud to the end. Stars the first time per chapter.
  Future<int> listened(String chapterId) async {
    if (!_listened.add(chapterId)) return 0;
    await addStars(starsPerListen);
    return starsPerListen;
  }

  /// A quick win finished with [right] of 3. Stars (one per right answer, two
  /// more for all three) are given once a day per chapter, so it can't be
  /// played over and over for stars. Returns the stars given.
  Future<int> quickWin(String chapterId, int right) async {
    final best = _quickWinBest[chapterId] ?? 0;
    if (right > best) _quickWinBest[chapterId] = right;
    final today = _key(_clock());
    if (_quickWinDay[chapterId] == today) {
      await _changed();
      return 0;
    }
    _quickWinDay[chapterId] = today;
    final n = right + (right >= 3 ? 2 : 0);
    if (n == 0) {
      await _changed();
      return 0;
    }
    await addStars(n);
    return n;
  }

  bool quickWinDoneToday(String chapterId) => _quickWinDay[chapterId] == _key(_clock());
  int quickWinBest(String chapterId) => _quickWinBest[chapterId] ?? 0;

  // Boss battles at the end of a chapter.

  BossRecord? boss(String chapterId) => _bosses[chapterId];
  bool bossBeaten(String chapterId) => (_bosses[chapterId]?.wins ?? 0) > 0;

  /// Chapters whose boss battle was won at least once.
  Set<String> get bossesBeaten => {for (final e in _bosses.entries) if (e.value.wins > 0) e.key};

  /// Records a boss battle. A win pays [starsForWin] the first time; a later
  /// win pays only what a better result adds, so a boss can't be farmed for
  /// stars. Returns the stars given.
  Future<int> bossResult(String chapterId, {required bool won, required int heartsLeft, required int starsForWin}) async {
    final old = _bosses[chapterId] ?? BossRecord();
    final rec = BossRecord(
      tries: old.tries + 1,
      wins: old.wins + (won ? 1 : 0),
      bestHearts: won && heartsLeft > old.bestHearts ? heartsLeft : old.bestHearts,
      paid: old.paid,
      lastAt: _clock().millisecondsSinceEpoch,
    );
    final add = won ? (starsForWin - old.paid).clamp(0, 1 << 20) : 0;
    rec.paid += add;
    _bosses[chapterId] = rec;
    if (add > 0) {
      await addStars(add);
    } else {
      await _changed();
    }
    return add;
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
        'level': level.number,
        'badges': _badges.keys.toList(),
        'days': _days.toList(),
        'classes': [for (final c in _classes) c.toJson()],
        'bosses': {for (final e in _bosses.entries) e.key: e.value.toJson()},
      };
}

/// What happened in one chapter's boss battles.
class BossRecord {
  BossRecord({this.tries = 0, this.wins = 0, this.bestHearts = 0, this.paid = 0, this.lastAt = 0});
  static const fullHearts = 3;
  final int tries;
  final int wins;

  /// Most hearts left in a win.
  final int bestHearts;

  /// Stars already given for this boss.
  int paid;
  final int lastAt;

  factory BossRecord.fromJson(Map<String, dynamic> j) => BossRecord(
        tries: (j['t'] as num?)?.toInt() ?? 0,
        wins: (j['w'] as num?)?.toInt() ?? 0,
        bestHearts: (j['h'] as num?)?.toInt() ?? 0,
        paid: (j['p'] as num?)?.toInt() ?? 0,
        lastAt: (j['at'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {'t': tries, 'w': wins, 'h': bestHearts, 'p': paid, 'at': lastAt};
}
