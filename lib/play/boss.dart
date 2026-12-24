import 'dart:math' as math;

import '../models/catalogue.dart';
import '../models/practice.dart';
import '../offline/answer_matcher.dart';

/// The boss battle at the end of a chapter: a timed run of questions with
/// three hearts, built on the phone from the chapter's own practice
/// questions, its key ideas and, where it has them, its ready answers.
/// Nothing is asked of the AI teacher, so it works with no internet.
class BossBattle {
  /// Questions in one battle.
  static const rounds = 8;

  /// Hearts at the start. A wrong answer, or time running out, costs one.
  static const hearts = 3;

  /// A chapter needs at least this many of its own practice questions, and
  /// [minPool] questions in all, for a battle worth fighting.
  static const minOwn = 5;
  static const minPool = rounds;

  /// Stars for the first win: [winStars] plus [starsPerHeart] for each heart
  /// left. A later win only pays what it adds over the best so far.
  static const winStars = 10;
  static const starsPerHeart = 2;

  static int starsFor(int heartsLeft) => winStars + starsPerHeart * heartsLeft.clamp(0, hearts);

  /// Seconds for one question. Younger classes and longer questions get more.
  static int secondsFor(int classNo, PracticeQuestion q) {
    final base = classNo <= 5 ? 45 : (classNo <= 8 ? 35 : 30);
    final long = q.q.length > 120 ? 10 : 0;
    return base + long;
  }

  /// Every question a battle can use for this chapter: its practice
  /// questions first, then the ones made from ready answers and key ideas.
  static List<PracticeQuestion> pool({
    required String chapterId,
    required List<PracticeQuestion> own,
    List<ReadyAnswer> ready = const [],
    StudyNotes? notes,
  }) =>
      [
        ...own,
        ..._fromReady(chapterId, ready),
        ..._fromIdeas(chapterId, notes),
      ];

  static List<PracticeQuestion> poolFor(Catalogue cat, String chapterId) => pool(
        chapterId: chapterId,
        own: cat.questions[chapterId] ?? const [],
        ready: cat.answers[chapterId] ?? const [],
        notes: cat.notes[chapterId],
      );

  /// Whether the chapter has enough questions for a real battle.
  static bool canFight(Catalogue cat, String chapterId) {
    final own = cat.questions[chapterId]?.length ?? 0;
    return own >= minOwn && poolFor(cat, chapterId).length >= minPool;
  }

  /// The questions for one battle. The student's weak topics come in first,
  /// then questions not yet answered right, then the rest; the chosen ones are
  /// shuffled, and so are their answer choices, so a battle can't be won by
  /// remembering where the answer sat.
  static List<PracticeQuestion> pick({
    required List<PracticeQuestion> pool,
    Iterable<String> weakTopics = const [],
    Set<String> answeredRight = const {},
    math.Random? rand,
    int count = rounds,
  }) {
    final r = rand ?? math.Random();
    final weak = weakTopics.map((t) => t.toLowerCase()).toSet();
    bool isWeak(PracticeQuestion q) => q.topic.isNotEmpty && weak.contains(q.topic.toLowerCase());
    bool isMade(PracticeQuestion q) => q.id.startsWith(madePrefix);
    final groups = <List<PracticeQuestion>>[
      [for (final q in pool) if (!isMade(q) && isWeak(q)) q],
      [for (final q in pool) if (!isMade(q) && !isWeak(q) && !answeredRight.contains(q.id)) q],
      [for (final q in pool) if (isMade(q)) q],
      [for (final q in pool) if (!isMade(q) && !isWeak(q) && answeredRight.contains(q.id)) q],
    ];
    final chosen = <PracticeQuestion>[];
    for (final g in groups) {
      g.shuffle(r);
      for (final q in g) {
        if (chosen.length >= count) break;
        chosen.add(q);
      }
    }
    chosen.shuffle(r);
    return [for (final q in chosen) shuffleOptions(q, r)];
  }

  /// The same question with its choices in a new order.
  static PracticeQuestion shuffleOptions(PracticeQuestion q, math.Random r) {
    final order = List.generate(q.options.length, (i) => i)..shuffle(r);
    return PracticeQuestion(
      id: q.id,
      chapterId: q.chapterId,
      q: q.q,
      options: [for (final i in order) q.options[i]],
      answer: order.indexOf(q.answer),
      hint: q.hint,
      explain: q.explain,
      topic: q.topic,
    );
  }

  /// Ids of questions made here start with this, so they are never mixed up
  /// with the chapter's own questions in the progress tracker.
  static const madePrefix = 'boss.';

  static String _first(String a) {
    final m = RegExp(r'^(.+?[.!?])(\s|$)').firstMatch(a.trim());
    final s = m?.group(1) ?? a.trim();
    return s.length > 140 ? '${s.substring(0, 137)}…' : s;
  }

  /// "Which of these answers …?" from the chapter's ready answers. Only
  /// with four or more, so there are three real wrong choices.
  static List<PracticeQuestion> _fromReady(String chapterId, List<ReadyAnswer> ready) {
    if (ready.length < 4) return const [];
    final out = <PracticeQuestion>[];
    for (var i = 0; i < ready.length; i++) {
      final right = _first(ready[i].a);
      final wrong = <String>[];
      for (var k = 1; k < ready.length && wrong.length < 3; k++) {
        final w = _first(ready[(i + k) % ready.length].a);
        if (w != right && !wrong.contains(w)) wrong.add(w);
      }
      if (wrong.length < 3) continue;
      out.add(PracticeQuestion(
        id: '${madePrefix}ready.$chapterId.$i',
        chapterId: chapterId,
        q: ready[i].q,
        options: [right, ...wrong],
        answer: 0,
        hint: 'Think about what the chapter says about this.',
        explain: right,
        topic: ready[i].topic,
      ));
    }
    return out;
  }

  /// "Which key idea is this about?" from the notes, with the other ideas'
  /// names as the wrong choices.
  static List<PracticeQuestion> _fromIdeas(String chapterId, StudyNotes? n) {
    if (n == null || n.ideas.length < 4) return const [];
    final names = [for (var i = 0; i < n.ideas.length; i++) n.label(i)];
    if (names.toSet().length != names.length) return const [];
    final out = <PracticeQuestion>[];
    for (var i = 0; i < n.ideas.length; i++) {
      final wrong = [for (var k = 1; k <= 3; k++) names[(i + k) % names.length]];
      out.add(PracticeQuestion(
        id: '${madePrefix}idea.$chapterId.$i',
        chapterId: chapterId,
        q: 'Which key idea is this about?\n\n${n.ideas[i]}',
        options: [names[i], ...wrong],
        answer: 0,
        hint: 'Look at the key idea cards in Notes.',
        explain: n.ideas[i],
        topic: names[i],
      ));
    }
    return out;
  }
}
