import 'dart:math' as math;

/// One prepared teacher answer: a common question about a chapter, a few
/// other ways students ask it, and the answer.
class ReadyAnswer {
  ReadyAnswer({required this.q, required this.a, this.alts = const [], this.topic = ''});
  final String q;
  final String a;
  final List<String> alts;
  final String topic;

  static ReadyAnswer? tryParse(Object? j) {
    if (j is! Map) return null;
    final q = (j['q'] ?? '').toString().trim();
    final a = (j['a'] ?? '').toString().trim();
    if (q.isEmpty || a.isEmpty) return null;
    return ReadyAnswer(
      q: q,
      a: a,
      alts: [for (final x in (j['alts'] as List? ?? const [])) x.toString()],
      topic: (j['topic'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {'q': q, 'alts': alts, 'a': a, 'topic': topic};
}

/// What the offline matcher found for a question.
class MatchResult {
  MatchResult(this.best, this.score, this.others);

  /// The closest prepared answer, or null when nothing is close enough.
  final ReadyAnswer? best;
  final double score;

  /// Other prepared questions that are fairly close, to offer as suggestions.
  final List<ReadyAnswer> others;
}

/// Finds the prepared answer closest to a student's question, on the phone,
/// without the internet. It compares words (ignoring small words and simple
/// endings like -s, -ing and -ed), giving rare words more weight.
class AnswerMatcher {
  AnswerMatcher(List<ReadyAnswer> answers) : answers = List.unmodifiable(answers) {
    for (final a in this.answers) {
      final keys = [a.q, ...a.alts];
      final vec = <String, double>{};
      for (final k in keys) {
        for (final w in terms(k)) {
          vec[w] = (vec[w] ?? 0) + 1;
        }
      }
      // A little weight from the answer and topic, so a question that uses the
      // answer's words can still find it.
      for (final w in terms('${a.topic} ${a.a}')) {
        vec[w] = (vec[w] ?? 0) + 0.15;
      }
      _docs.add(vec);
      for (final w in vec.keys) {
        _df[w] = (_df[w] ?? 0) + 1;
      }
    }
  }

  final List<ReadyAnswer> answers;
  final List<Map<String, double>> _docs = [];
  final Map<String, int> _df = {};

  /// How close a question has to be before its answer is given straight away.
  static const threshold = 0.33;

  double _idf(String w) => math.log((answers.length + 1) / ((_df[w] ?? 0) + 0.5)) + 1;

  MatchResult match(String question, {int suggestions = 3}) {
    final q = <String, double>{};
    for (final w in terms(question)) {
      q[w] = (q[w] ?? 0) + 1;
    }
    if (q.isEmpty || answers.isEmpty) return MatchResult(null, 0, const []);
    final qv = {for (final e in q.entries) e.key: e.value * _idf(e.key)};
    final qn = _norm(qv);
    final scored = <(int, double)>[];
    for (var i = 0; i < _docs.length; i++) {
      final d = _docs[i];
      var dot = 0.0;
      for (final e in qv.entries) {
        final x = d[e.key];
        if (x != null) dot += e.value * x * _idf(e.key);
      }
      if (dot == 0) continue;
      final dn = _norm({for (final e in d.entries) e.key: e.value * _idf(e.key)});
      scored.add((i, dot / (qn * dn)));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    if (scored.isEmpty) return MatchResult(null, 0, const []);
    final top = scored.first;
    final best = top.$2 >= threshold ? answers[top.$1] : null;
    final others = [
      for (final s in scored.skip(best == null ? 0 : 1).take(suggestions))
        if (s.$2 >= 0.12) answers[s.$1]
    ];
    return MatchResult(best, top.$2, others);
  }

  static double _norm(Map<String, double> v) {
    var s = 0.0;
    for (final x in v.values) {
      s += x * x;
    }
    return math.sqrt(s);
  }

  static const _stop = {
    'a', 'an', 'the', 'is', 'are', 'was', 'were', 'be', 'been', 'am', 'do', 'does', 'did',
    'of', 'in', 'on', 'at', 'to', 'for', 'from', 'by', 'with', 'and', 'or', 'it', 'its',
    'this', 'that', 'these', 'those', 'i', 'me', 'my', 'you', 'your', 'we', 'our', 'can',
    'could', 'would', 'should', 'will', 'please', 'tell', 'explain', 'about', 'what', 'whats',
    'how', 'why', 'which', 'when', 'where', 'who', 'there', 'here', 'some', 'any', 'so',
    'if', 'as', 'into', 'than', 'then', 'also', 'just', 'give', 'example', 'mean', 'meaning',
    'sir', 'madam', 'maam', 'teacher', 'kindly', 'help', 'understand', 'know', 'want',
    'chapter', 'simple', 'word', 'words', 'question', 'answer', 'us', 'get', 'has', 'have', 'had',
  };

  /// The words of [s] that carry meaning, lower-cased and with simple endings removed.
  static List<String> terms(String s) {
    final out = <String>[];
    for (final raw in s.toLowerCase().split(RegExp(r"[^a-z0-9]+"))) {
      if (raw.isEmpty || _stop.contains(raw)) continue;
      final w = stem(raw);
      if (w.isEmpty || _stop.contains(w)) continue;
      out.add(w);
    }
    return out;
  }

  /// A very light stemmer: enough for "progressions" ~ "progression",
  /// "finding" ~ "find", "divided" ~ "divide".
  static String stem(String w) {
    if (w.length <= 3 || RegExp(r'^\d+$').hasMatch(w)) return w;
    if (w.endsWith('ies') && w.length > 4) return '${w.substring(0, w.length - 3)}y';
    if (w.endsWith('sses')) return w.substring(0, w.length - 2);
    if (w.endsWith('ing') && w.length > 5) return _trimE(w.substring(0, w.length - 3));
    if (w.endsWith('ed') && w.length > 4) return _trimE(w.substring(0, w.length - 2));
    if (w.endsWith('es') && w.length > 4 && RegExp(r'(sh|ch|x|z|ss)es$').hasMatch(w)) {
      return w.substring(0, w.length - 2);
    }
    if (w.endsWith('s') && !w.endsWith('ss') && !w.endsWith('us') && !w.endsWith('is')) {
      return _trimE(w.substring(0, w.length - 1));
    }
    return _trimE(w);
  }

  static String _trimE(String w) => w.length > 4 && w.endsWith('e') ? w.substring(0, w.length - 1) : w;
}
