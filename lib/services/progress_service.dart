import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/practice.dart';

enum ChapterStatus { notStarted, read, practised, mastered }

extension ChapterStatusLabel on ChapterStatus {
  String get label => switch (this) {
        ChapterStatus.notStarted => 'Not started',
        ChapterStatus.read => 'Read',
        ChapterStatus.practised => 'Practised',
        ChapterStatus.mastered => 'Mastered',
      };
}

/// One answered practice question. `correct` means right on the first try.
class Attempt {
  Attempt({
    required this.qid,
    required this.chapterId,
    required this.question,
    required this.given,
    required this.answer,
    required this.topic,
    required this.correct,
    required this.at,
  });
  final String qid;
  final String chapterId;
  final String question;
  final String given;
  final String answer;
  final String topic;
  final bool correct;
  final int at;

  factory Attempt.fromJson(Map<String, dynamic> j) => Attempt(
        qid: j['qid'] as String,
        chapterId: j['c'] as String,
        question: j['q'] as String,
        given: j['g'] as String,
        answer: j['a'] as String,
        topic: (j['t'] ?? '') as String,
        correct: j['ok'] as bool,
        at: j['at'] as int,
      );

  Map<String, dynamic> toJson() => {
        'qid': qid,
        'c': chapterId,
        'q': question,
        'g': given,
        'a': answer,
        't': topic,
        'ok': correct,
        'at': at,
      };
}

/// A question waiting to be revised. It comes back after 1, 3, 7 and 21 days.
class ReviewItem {
  ReviewItem({required this.question, required this.box, required this.due});
  final PracticeQuestion question;
  int box;
  int due;

  factory ReviewItem.fromJson(Map<String, dynamic> j) => ReviewItem(
        question: PracticeQuestion.tryParse(
            j['q'] as Map<String, dynamic>, (j['q'] as Map<String, dynamic>)['chapterId'] as String)!,
        box: j['box'] as int,
        due: j['due'] as int,
      );

  Map<String, dynamic> toJson() => {'q': question.toJson(), 'box': box, 'due': due};
}

/// Learning progress, kept on this phone only (no account or server needed).
class ProgressService extends ChangeNotifier {
  ProgressService({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  static const intervals = [1, 3, 7, 21];
  static const dailyLimit = 10;

  final DateTime Function() _clock;
  late SharedPreferences _p;
  final Set<String> _read = {};
  final List<Attempt> _attempts = [];
  final Map<String, ReviewItem> _review = {};

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    _read.addAll(_p.getStringList('progress.read') ?? const []);
    try {
      for (final a in jsonDecode(_p.getString('progress.attempts') ?? '[]') as List) {
        _attempts.add(Attempt.fromJson(a as Map<String, dynamic>));
      }
      for (final r in jsonDecode(_p.getString('progress.review') ?? '[]') as List) {
        final item = ReviewItem.fromJson(r as Map<String, dynamic>);
        _review[item.question.id] = item;
      }
    } catch (_) {
      // Damaged saved data: start fresh rather than crash.
      _attempts.clear();
      _review.clear();
    }
  }

  DateTime get _today {
    final n = _clock();
    return DateTime(n.year, n.month, n.day);
  }

  int _dayStart(int daysAhead) => _today.add(Duration(days: daysAhead)).millisecondsSinceEpoch;

  Future<void> _save() async {
    await _p.setStringList('progress.read', _read.toList());
    await _p.setString('progress.attempts', jsonEncode([for (final a in _attempts) a.toJson()]));
    await _p.setString('progress.review', jsonEncode([for (final r in _review.values) r.toJson()]));
  }

  /// Everything saved here, for a backup on the teacher server.
  Map<String, dynamic> snapshot() => {
        'read': _read.toList(),
        'attempts': [for (final a in _attempts) a.toJson()],
        'review': [for (final r in _review.values) r.toJson()],
        'at': _clock().millisecondsSinceEpoch,
      };

  Future<void> markRead(String chapterId) async {
    if (_read.add(chapterId)) {
      await _save();
      notifyListeners();
    }
  }

  /// Records a practice answer. A question missed on the first try goes into
  /// Revise today from tomorrow.
  Future<void> recordPractice(PracticeQuestion q, {required bool correct, required String given}) async {
    _read.add(q.chapterId);
    _attempts.add(Attempt(
      qid: q.id,
      chapterId: q.chapterId,
      question: q.q,
      given: given,
      answer: q.answerText,
      topic: q.topic,
      correct: correct,
      at: _clock().millisecondsSinceEpoch,
    ));
    if (_attempts.length > 400) _attempts.removeRange(0, _attempts.length - 400);
    if (!correct) {
      _review[q.id] = ReviewItem(question: q, box: 0, due: _dayStart(intervals[0]));
    }
    await _save();
    notifyListeners();
  }

  /// Records an answer in Revise today and schedules the next return.
  Future<void> recordReview(PracticeQuestion q, {required bool correct}) async {
    final item = _review[q.id] ?? ReviewItem(question: q, box: 0, due: 0);
    if (correct) {
      item.box += 1;
      if (item.box >= intervals.length) {
        _review.remove(q.id); // learned
      } else {
        item.due = _dayStart(intervals[item.box]);
        _review[q.id] = item;
      }
    } else {
      item
        ..box = 0
        ..due = _dayStart(intervals[0]);
      _review[q.id] = item;
    }
    await _save();
    notifyListeners();
  }

  /// Homework from a class: the questions come up in Revise today from
  /// tomorrow. Questions already waiting keep their place.
  Future<void> assignHomework(List<PracticeQuestion> questions) async {
    var added = false;
    for (final q in questions) {
      if (_review.containsKey(q.id)) continue;
      _review[q.id] = ReviewItem(question: q, box: 0, due: _dayStart(intervals[0]));
      added = true;
    }
    if (!added) return;
    await _save();
    notifyListeners();
  }

  /// Practice and revision answers from the last [days] days, today included.
  List<Attempt> attemptsInLast(int days) {
    final from = _dayStart(1 - days);
    return [for (final a in _attempts) if (a.at >= from) a];
  }

  /// Topics answered wrong in the last [days] days whose latest answer is
  /// still wrong, most missed first.
  List<String> weakTopicsInLast(int days) {
    final latest = <String, Attempt>{};
    for (final a in attemptsInLast(days)) {
      latest[a.qid] = a;
    }
    final count = <String, int>{};
    for (final a in latest.values) {
      if (!a.correct && a.topic.isNotEmpty) count[a.topic] = (count[a.topic] ?? 0) + 1;
    }
    return (count.keys.toList()..sort((a, b) => count[b]!.compareTo(count[a]!)));
  }

  /// The chapter of the newest wrong answer, if any.
  String? get lastWeakChapter {
    for (final a in _attempts.reversed) {
      if (!a.correct && weakTopics(a.chapterId).isNotEmpty) return a.chapterId;
    }
    return null;
  }

  /// Latest attempt for each question in a chapter.
  Map<String, Attempt> _latest(String chapterId) {
    final out = <String, Attempt>{};
    for (final a in _attempts) {
      if (a.chapterId == chapterId) out[a.qid] = a;
    }
    return out;
  }

  /// Questions whose latest answer was right on the first try.
  Set<String> answeredRight(String chapterId) =>
      {for (final a in _latest(chapterId).values) if (a.correct) a.qid};

  ({int right, int tried}) score(String chapterId) {
    final latest = _latest(chapterId).values;
    return (right: latest.where((a) => a.correct).length, tried: latest.length);
  }

  ChapterStatus status(String chapterId) {
    final s = score(chapterId);
    if (s.tried >= 5 && s.right * 5 >= s.tried * 4) return ChapterStatus.mastered;
    if (s.tried > 0) return ChapterStatus.practised;
    if (_read.contains(chapterId)) return ChapterStatus.read;
    return ChapterStatus.notStarted;
  }

  /// Topics whose latest answer was wrong.
  List<String> weakTopics(String chapterId) => {
        for (final a in _latest(chapterId).values)
          if (!a.correct && a.topic.isNotEmpty) a.topic
      }.toList();

  /// The student's latest wrong answers in a chapter, newest first, for the teacher.
  List<Attempt> recentMistakes(String chapterId, {int limit = 5}) =>
      _latest(chapterId).values.where((a) => !a.correct).toList().reversed.take(limit).toList();

  /// Questions due today or earlier, oldest due first, at most [dailyLimit].
  List<PracticeQuestion> dueToday() {
    final end = _dayStart(0);
    final due = _review.values.where((r) => r.due <= end).toList()
      ..sort((a, b) => a.due.compareTo(b.due));
    return [for (final r in due.take(dailyLimit)) r.question];
  }

  /// How many questions are waiting for a later day.
  int get dueLater {
    final end = _dayStart(0);
    return _review.values.where((r) => r.due > end).length;
  }
}
