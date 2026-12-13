/// One tap-to-answer practice question. Bundled questions are written in our
/// own words; more can be made by the teacher server for any chapter.
class PracticeQuestion {
  PracticeQuestion({
    required this.id,
    required this.chapterId,
    required this.q,
    required this.options,
    required this.answer,
    required this.hint,
    required this.explain,
    this.topic = '',
  });
  final String id;
  final String chapterId;
  final String q;
  final List<String> options;
  final int answer;
  final String hint;
  final String explain;
  final String topic;

  String get answerText => options[answer];

  /// Returns null when the data is not a usable question.
  static PracticeQuestion? tryParse(Map<String, dynamic> j, String chapterId) {
    final options = [for (final o in (j['options'] as List? ?? const [])) o.toString()];
    final answer = (j['answer'] as num?)?.toInt() ?? -1;
    final q = (j['q'] ?? '').toString().trim();
    if (q.isEmpty || options.length < 2 || answer < 0 || answer >= options.length) return null;
    return PracticeQuestion(
      id: (j['id'] ?? '$chapterId.${q.hashCode.toUnsigned(32)}').toString(),
      chapterId: (j['chapterId'] ?? chapterId).toString(),
      q: q,
      options: options,
      answer: answer,
      hint: (j['hint'] ?? '').toString(),
      explain: (j['explain'] ?? '').toString(),
      topic: (j['topic'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'chapterId': chapterId,
        'q': q,
        'options': options,
        'answer': answer,
        'hint': hint,
        'explain': explain,
        'topic': topic,
      };
}
