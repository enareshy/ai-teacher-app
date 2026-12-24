import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/catalogue.dart';
import '../models/practice.dart';
import '../offline/answer_matcher.dart';
import '../play/boss.dart';
import '../play/boss_screen.dart';
import '../services/app_state.dart';
import '../services/progress_service.dart';
import '../services/rewards_service.dart';
import '../services/teacher_api.dart';
import 'quiz_runner.dart';

/// Checked practice for one chapter: tap-to-answer questions marked at once,
/// and short written answers marked by the teacher.
class PracticeTab extends StatefulWidget {
  const PracticeTab({super.key, required this.chapterRef});
  final ChapterRef chapterRef;

  @override
  State<PracticeTab> createState() => _PracticeTabState();
}

class _PracticeTabState extends State<PracticeTab> with AutomaticKeepAliveClientMixin {
  static const roundSize = 5;
  List<PracticeQuestion>? _round;
  List<PracticeQuestion> _made = [];
  bool _making = false;
  String? _makeNote;

  String get _id => widget.chapterRef.chapter.id;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final cached = context.read<AppState>().cachedQuiz(_id);
    if (cached != null) {
      try {
        _made = [
          for (final q in jsonDecode(cached) as List)
            ?PracticeQuestion.tryParse(q as Map<String, dynamic>, _id)
        ];
      } catch (_) {}
    }
  }

  List<PracticeQuestion> get _all => [
        ...context.read<Catalogue>().questions[_id] ?? const <PracticeQuestion>[],
        ..._made,
      ];

  List<String> get _writtenQuestions {
    final bundled = context.read<Catalogue>().notes[_id];
    if (bundled != null) return bundled.quiz;
    final cached = context.read<AppState>().cachedNotes(_id);
    if (cached == null) return const [];
    try {
      return StudyNotes.fromJson(jsonDecode(cached) as Map<String, dynamic>).quiz;
    } catch (_) {
      return const [];
    }
  }

  void _start() {
    final right = context.read<ProgressService>().answeredRight(_id);
    final all = _all;
    // Questions not yet answered right come first.
    final ordered = [
      ...all.where((q) => !right.contains(q.id)),
      ...all.where((q) => right.contains(q.id)),
    ];
    setState(() => _round = ordered.take(roundSize).toList());
  }

  Future<void> _makeMore() async {
    setState(() => _making = true);
    final res = await context.read<TeacherApi>().quiz(widget.chapterRef);
    if (!mounted) return;
    setState(() => _making = false);
    if (res.questions.isEmpty) {
      // Shown on the page, not as a passing snackbar, so it can't be missed.
      setState(() => _makeNote = res.message ?? 'No new questions could be made just now. Please try again.');
      return;
    }
    _makeNote = null;
    final known = {for (final q in _all) q.q};
    final fresh = res.questions.where((q) => !known.contains(q.q)).toList();
    _made = [..._made, ...fresh];
    await context.read<AppState>().saveQuiz(_id, jsonEncode([for (final q in _made) q.toJson()]));
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(res.demo
            ? 'Added ${fresh.length} sample questions (demo mode).'
            : 'Added ${fresh.length} new questions.')));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final progress = context.read<ProgressService>();
    if (_round != null) {
      return QuizRunner(
        questions: _round!,
        onAnswered: (q, correct, given) async {
          await progress.recordPractice(q, correct: correct, given: given);
          if (correct && context.mounted) await context.read<RewardsService>().addStars(RewardsService.starPerCheck);
        },
        onFinished: () => setState(() => _round = null),
        finishedNote: 'The questions you missed will come back in Revise today from tomorrow.',
      );
    }
    context.watch<ProgressService>();
    final t = Theme.of(context);
    final status = progress.status(_id);
    final score = progress.score(_id);
    final weak = progress.weakTopics(_id);
    final all = _all;
    final written = _writtenQuestions;
    final ready = context.read<Catalogue>().answers[_id] ?? const <ReadyAnswer>[];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ChapterStatusIcon(status: status),
                    const SizedBox(width: 8),
                    Text(status.label, style: t.textTheme.titleMedium),
                  ],
                ),
                const SizedBox(height: 6),
                Text(score.tried == 0
                    ? 'Answer a few questions to see how well you know this chapter.'
                    : '${score.right} of ${score.tried} questions right on your latest try.'),
                if (weak.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text('Practise more: ${weak.join(', ')}', style: t.textTheme.bodyMedium),
                ],
              ],
            ),
          ),
        ),
        if (widget.chapterRef.curriculum == Curriculum.ncert &&
            BossBattle.canFight(context.read<Catalogue>(), _id))
          _BossCard(chapterRef: widget.chapterRef),
        const SizedBox(height: 16),
        Text('Tap-to-answer questions', style: t.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          all.isEmpty
              ? 'There are no ready questions for this chapter yet. The teacher can make some.'
              : 'Marked at once. Ask for a hint before you answer if you are stuck.',
          style: t.textTheme.bodyMedium,
        ),
        const SizedBox(height: 10),
        if (all.isNotEmpty)
          FilledButton.icon(
            onPressed: _start,
            icon: const Icon(Icons.play_arrow),
            label: Text('Start practice (${all.length < roundSize ? all.length : roundSize} questions)'),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _making ? null : _makeMore,
          icon: _making
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.auto_awesome_outlined),
          label: Text(all.isEmpty ? 'Make practice questions' : 'Get new questions from the teacher'),
        ),
        if (_makeNote != null)
          Card(
            color: t.colorScheme.secondaryContainer,
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(_makeNote!),
              subtitle: ready.isEmpty ? null : const Text('Meanwhile, try the questions with answers below.'),
            ),
          ),
        if (ready.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('Questions with answers', style: t.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text('Think of your answer first, then tap to check it.', style: t.textTheme.bodyMedium),
          for (final a in ready)
            Card(
              child: ExpansionTile(
                leading: const Icon(Icons.quiz_outlined),
                title: Text(a.q),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(a.a)],
              ),
            ),
        ],
        const SizedBox(height: 24),
        Text('Write an answer', style: t.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          written.isEmpty
              ? 'Open the Notes tab first: its questions will appear here to answer in writing.'
              : 'Write a short answer and the teacher will mark it.',
          style: t.textTheme.bodyMedium,
        ),
        for (final q in written)
          Card(
            child: ListTile(
              leading: const Icon(Icons.edit_note),
              title: Text(q),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (_) => WriteAnswerSheet(chapterRef: widget.chapterRef, question: q),
              ),
            ),
          ),
      ],
    );
  }
}

/// The way into the chapter's boss battle.
class _BossCard extends StatelessWidget {
  const _BossCard({required this.chapterRef});
  final ChapterRef chapterRef;

  @override
  Widget build(BuildContext context) {
    final r = chapterRef;
    final rec = context.watch<RewardsService>().boss(r.chapter.id);
    final chapters = r.book.chapters;
    final i = chapters.indexWhere((c) => c.id == r.chapter.id);
    final next = i >= 0 && i + 1 < chapters.length
        ? ChapterRef(classNo: r.classNo, subject: r.subject, book: r.book, chapter: chapters[i + 1])
        : null;
    final beaten = rec != null && rec.wins > 0;
    return Card(
      color: const Color(0xFF3D1C5C),
      child: ListTile(
        key: const ValueKey('boss-card'),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Text(beaten ? '👑' : '🐉', style: const TextStyle(fontSize: 32)),
        title: const Text('Boss battle', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        subtitle: Text(
          beaten
              ? 'Beaten, best with ${rec.bestHearts} ${rec.bestHearts == 1 ? 'heart' : 'hearts'} left. Fight again for more stars.'
              : '${BossBattle.rounds} questions against the clock, ${BossBattle.hearts} hearts. Win to open the next chapter on the map.',
          style: const TextStyle(color: Colors.white70),
        ),
        trailing: const Icon(Icons.bolt, color: Color(0xFFFFC857)),
        onTap: () => openBossBattle(context, r, next: next),
      ),
    );
  }
}

class ChapterStatusIcon extends StatelessWidget {
  const ChapterStatusIcon({super.key, required this.status, this.size = 22});
  final ChapterStatus status;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (IconData icon, Color color) = switch (status) {
      ChapterStatus.notStarted => (Icons.radio_button_unchecked, cs.outline),
      ChapterStatus.read => (Icons.auto_stories_outlined, cs.primary),
      ChapterStatus.practised => (Icons.task_alt, cs.secondary),
      ChapterStatus.mastered => (Icons.workspace_premium, Colors.green.shade700),
    };
    return Semantics(
      label: status.label,
      child: Icon(icon, color: color, size: size),
    );
  }
}

class WriteAnswerSheet extends StatefulWidget {
  const WriteAnswerSheet({super.key, required this.chapterRef, required this.question});
  final ChapterRef chapterRef;
  final String question;

  @override
  State<WriteAnswerSheet> createState() => _WriteAnswerSheetState();
}

class _WriteAnswerSheetState extends State<WriteAnswerSheet> {
  final _answer = TextEditingController();
  bool _checking = false;
  CheckResult? _result;

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (_answer.text.trim().isEmpty) return;
    setState(() => _checking = true);
    final r = await context.read<TeacherApi>().check(widget.chapterRef, widget.question, _answer.text.trim());
    if (mounted) {
      setState(() {
        _checking = false;
        _result = r;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final r = _result;
    final title = switch (r?.verdict) {
      Verdict.correct => 'Correct!',
      Verdict.partly => 'Partly right',
      Verdict.notYet => 'Not yet',
      _ => 'Teacher\'s note',
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.question, style: t.textTheme.titleMedium),
            const SizedBox(height: 12),
            TextField(
              controller: _answer,
              minLines: 3,
              maxLines: 6,
              maxLength: 1500,
              decoration: const InputDecoration(hintText: 'Write your answer here'),
            ),
            FilledButton(
              onPressed: _checking ? null : _check,
              child: _checking
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Check my answer'),
            ),
            if (r != null) ...[
              const SizedBox(height: 16),
              Text(title, style: t.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(r.feedback),
              if (r.modelAnswer.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('A good answer', style: t.textTheme.titleSmall),
                Text(r.modelAnswer),
              ],
              if (r.demo)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('Demo', style: TextStyle(fontSize: 12, color: t.colorScheme.secondary)),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
