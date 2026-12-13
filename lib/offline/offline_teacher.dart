import 'dart:convert';

import '../models/catalogue.dart';
import '../models/practice.dart';
import '../services/app_state.dart';
import 'answer_matcher.dart';
import 'answer_store.dart';

/// An answer the phone found without the internet.
class OfflineAnswer {
  OfflineAnswer({required this.text, required this.found, this.suggestions = const []});

  /// What the teacher says.
  final String text;

  /// True when a prepared answer fitted the question.
  final bool found;

  /// Close prepared questions the student can tap instead.
  final List<String> suggestions;
}

/// The teacher's offline mode. It answers from what is already on the phone:
/// ready-made answers (bundled samples and download packs), study notes and
/// practice questions for the chapter.
class OfflineTeacher {
  OfflineTeacher({required this.catalogue, required this.state, required this.store});
  final Catalogue catalogue;
  final AppState state;
  final AnswerStore store;

  StudyNotes? notesFor(String id) {
    final bundled = catalogue.notes[id];
    if (bundled != null) return bundled;
    final cached = state.cachedNotes(id);
    if (cached == null) return null;
    try {
      final n = StudyNotes.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      return n.summary.startsWith('Demo notes') ? null : n;
    } catch (_) {
      return null;
    }
  }

  List<PracticeQuestion> questionsFor(String id) {
    final out = [...catalogue.questions[id] ?? const <PracticeQuestion>[]];
    final cached = state.cachedQuiz(id);
    if (cached != null) {
      try {
        out.addAll([
          for (final q in jsonDecode(cached) as List)
            ?PracticeQuestion.tryParse(q as Map<String, dynamic>, id)
        ]);
      } catch (_) {}
    }
    return out;
  }

  Future<List<ReadyAnswer>> answersFor(String id) async => [
        ...catalogue.answers[id] ?? const <ReadyAnswer>[],
        ...await store.load(id),
      ];

  /// True when the phone has anything the offline teacher can use for [id].
  Future<bool> hasContent(String id) async =>
      notesFor(id) != null || questionsFor(id).isNotEmpty || (await answersFor(id)).isNotEmpty;

  static final _summary = RegExp(
      r'(explain (this|the) chapter|summar|overview|what is (this|the) chapter about|chapter simply|teach me (this|the) chapter|step by step)',
      caseSensitive: false);
  static final _keyPoints =
      RegExp(r'(key (points|ideas)|main (points|ideas)|important (points|ideas)|revise)', caseSensitive: false);
  static final _quiz = RegExp(r'(quiz me|test me|ask me (some )?questions|practice questions)', caseSensitive: false);

  Future<OfflineAnswer> answer(ChapterRef r, String question) async {
    final id = r.chapter.id;
    final notes = notesFor(id);
    final qs = questionsFor(id);
    final ready = await answersFor(id);

    if (_quiz.hasMatch(question) && qs.isNotEmpty) {
      final pick = qs.take(3).toList();
      final lines = [
        for (var i = 0; i < pick.length; i++)
          '${i + 1}. ${pick[i].q}\n   ${[for (var j = 0; j < pick[i].options.length; j++) '${String.fromCharCode(65 + j)}) ${pick[i].options[j]}'].join('   ')}'
      ];
      return OfflineAnswer(
          found: true,
          text: 'Here are ${pick.length} questions to try:\n\n${lines.join('\n\n')}\n\n'
              'Open the Practice tab to answer them and see which ones you got right.');
    }
    if (notes != null && _keyPoints.hasMatch(question)) {
      return OfflineAnswer(
          found: true,
          text: 'The key points of "${r.chapter.title}":\n\n'
              '${[for (final i in notes.ideas) '• $i'].join('\n')}');
    }
    if (notes != null && _summary.hasMatch(question)) {
      return OfflineAnswer(
          found: true,
          text: '${notes.summary}\n\nThe main ideas:\n${[for (final i in notes.ideas.take(4)) '• $i'].join('\n')}');
    }

    final candidates = [
      ...ready,
      for (final q in qs)
        ReadyAnswer(
          q: q.q,
          a: 'The answer is "${q.answerText}". ${q.explain}'.trim(),
          topic: q.topic,
        ),
    ];
    final m = AnswerMatcher(candidates).match(question);
    final suggestions = [
      for (final o in m.others)
        if (ready.contains(o)) o.q
    ];
    if (m.best != null) {
      return OfflineAnswer(text: m.best!.a, found: true, suggestions: suggestions.take(2).toList());
    }
    final fallback = suggestions.isNotEmpty
        ? suggestions
        : [for (final a in ready.take(3)) a.q];
    return OfflineAnswer(text: '', found: false, suggestions: fallback);
  }
}
