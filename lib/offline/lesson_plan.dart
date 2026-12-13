import '../models/catalogue.dart';
import '../models/practice.dart';

/// One short teaching step of a class: what the teacher says, what goes on
/// the board, and a quick question to check the student understood.
class LessonStep {
  LessonStep({required this.say, required this.board, this.check, this.simpler = ''});

  /// What the teacher says aloud.
  final String say;

  /// A short line for the board, shown in large text.
  final String board;

  /// The check question after the step, if there is one.
  final PracticeQuestion? check;

  /// A simpler way to explain the step, used when the check is missed.
  final String simpler;
}

/// A guided class for one chapter, in the order a good teacher runs it:
/// a warm-up on the basics, short steps each with a check, a recap and
/// homework. It is made on the phone from the chapter's notes and practice
/// questions, or sent by the teacher server.
class LessonPlan {
  LessonPlan({
    required this.chapterId,
    required this.title,
    required this.warmup,
    required this.steps,
    required this.recap,
    required this.keyPoints,
    required this.homework,
    this.fromServer = false,
  });

  final String chapterId;
  final String title;

  /// Questions on the basics the chapter needs, asked before teaching.
  final List<PracticeQuestion> warmup;
  final List<LessonStep> steps;

  /// One or two sentences that sum up the class.
  final String recap;
  final List<String> keyPoints;

  /// Questions for later; they go into Revise today.
  final List<PracticeQuestion> homework;
  final bool fromServer;

  int get checkCount => warmup.length + steps.where((s) => s.check != null).length;

  static final _words = RegExp(r'[a-z0-9]+');
  static const _common = {
    'the', 'a', 'an', 'of', 'and', 'or', 'to', 'in', 'is', 'are', 'it', 'its', 'that', 'this', 'for',
    'on', 'by', 'with', 'as', 'be', 'which', 'what', 'how', 'why', 'we', 'you', 'can', 'from', 'at',
    'their', 'they', 'has', 'have', 'not', 'one', 'two', 'into', 'than', 'then', 'so', 'if', 'when',
  };

  static Set<String> _keywords(String s) => {
        for (final m in _words.allMatches(s.toLowerCase()))
          if (m[0]!.length > 2 && !_common.contains(m[0])) m[0]!
      };

  static List<String> _sentences(String s) => [
        for (final x in s.split(RegExp(r'(?<=[.!?])\s+')))
          if (x.trim().isNotEmpty) x.trim()
      ];

  /// A short board line: the first clause of [s], at most about 12 words.
  static String _boardLine(String s) {
    final first = s.split(RegExp(r'(?<=[.;:])\s+')).first.trim();
    final words = first.split(RegExp(r'\s+'));
    return words.length <= 14 ? first : '${words.take(12).join(' ')}…';
  }

  /// Builds a class from what is on the phone. [warmupPool] holds questions
  /// from the chapter before, used to check the basics first. Returns null
  /// when there are no notes to teach from.
  static LessonPlan? build({
    required ChapterRef chapter,
    required StudyNotes? notes,
    required List<PracticeQuestion> questions,
    List<PracticeQuestion> warmupPool = const [],
  }) {
    if (notes == null || (notes.summary.trim().isEmpty && notes.ideas.isEmpty)) return null;
    final unused = [...questions];

    // Match each idea with the question that shares the most words with it.
    PracticeQuestion? takeBest(String idea) {
      if (unused.isEmpty) return null;
      final k = _keywords(idea);
      var best = unused.first;
      var bestScore = -1;
      for (final q in unused) {
        final score = _keywords('${q.q} ${q.topic} ${q.answerText}').intersection(k).length;
        if (score > bestScore) {
          best = q;
          bestScore = score;
        }
      }
      unused.remove(best);
      return best;
    }

    final intro = _sentences(notes.summary);
    final steps = <LessonStep>[
      if (intro.isNotEmpty)
        LessonStep(
          say: 'Today we are learning "${chapter.chapter.title}". ${intro.take(2).join(' ')}',
          board: chapter.chapter.title,
        ),
      for (final idea in notes.ideas)
        () {
          final q = takeBest(idea);
          return LessonStep(
            say: idea,
            board: _boardLine(idea),
            check: q,
            simpler: q == null ? '' : [q.explain, if (q.hint.isNotEmpty) 'Hint: ${q.hint}'].join(' ').trim(),
          );
        }(),
    ];

    // Warm-up: basics from the chapter before; if there are none, one easy
    // question from this chapter that the steps don't use.
    final warmup = warmupPool.isNotEmpty
        ? warmupPool.take(2).toList()
        : [if (unused.isNotEmpty) unused.removeAt(0)];

    return LessonPlan(
      chapterId: chapter.chapter.id,
      title: chapter.chapter.title,
      warmup: warmup,
      steps: steps,
      recap: intro.isEmpty ? 'That was "${chapter.chapter.title}".' : intro.first,
      keyPoints: notes.ideas,
      homework: unused.take(3).toList(),
    );
  }

  /// Reads a class sent by the teacher server. Returns null when it is not usable.
  static LessonPlan? fromJson(Map<String, dynamic> j, ChapterRef chapter) {
    final id = chapter.chapter.id;
    var n = 0;
    PracticeQuestion? q(Object? x) {
      if (x is! Map<String, dynamic>) return null;
      return PracticeQuestion.tryParse({...x, 'id': '$id.lesson.${n++}'}, id);
    }

    final steps = <LessonStep>[
      for (final s in (j['steps'] as List? ?? const []))
        if (s is Map<String, dynamic> && (s['say'] ?? '').toString().trim().isNotEmpty)
          LessonStep(
            say: s['say'].toString().trim(),
            board: (s['board'] ?? '').toString().trim().isEmpty
                ? _boardLine(s['say'].toString())
                : s['board'].toString().trim(),
            check: q(s['check']),
            simpler: (s['simpler'] ?? '').toString().trim(),
          ),
    ];
    if (steps.isEmpty) return null;
    return LessonPlan(
      chapterId: id,
      title: chapter.chapter.title,
      warmup: [for (final x in (j['warmup'] as List? ?? const [])) ?q(x)],
      steps: steps,
      recap: (j['recap'] ?? '').toString(),
      keyPoints: [for (final k in (j['keyPoints'] as List? ?? const [])) k.toString()],
      homework: [for (final x in (j['homework'] as List? ?? const [])) ?q(x)],
      fromServer: true,
    );
  }
}
