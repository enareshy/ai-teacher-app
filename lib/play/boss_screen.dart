import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../layout.dart';
import '../models/catalogue.dart';
import '../models/practice.dart';
import '../screens/chapter_screen.dart';
import '../services/progress_service.dart';
import '../services/rewards_service.dart';
import 'boss.dart';
import 'games.dart' show TeacherSays;

/// Opens the boss battle of a chapter, with questions picked for this
/// student. [next] is the chapter its win opens on the map, if any.
Future<void> openBossBattle(BuildContext context, ChapterRef r, {ChapterRef? next, math.Random? rand}) async {
  final cat = context.read<Catalogue>();
  final progress = context.read<ProgressService>();
  final id = r.chapter.id;
  final weak = progress.weakTopics(id);
  final questions = BossBattle.pick(
    pool: BossBattle.poolFor(cat, id),
    weakTopics: weak,
    answeredRight: progress.answeredRight(id),
    rand: rand,
  );
  await Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => BossBattleScreen(chapterRef: r, questions: questions, weakTopics: weak, next: next),
  ));
}

enum _Phase { intro, fight, won, lost }

/// A timed run of questions with three hearts. A wrong answer or running out
/// of time costs a heart; answering them all with a heart left beats the boss.
class BossBattleScreen extends StatefulWidget {
  const BossBattleScreen({
    super.key,
    required this.chapterRef,
    required this.questions,
    this.weakTopics = const [],
    this.next,
  });
  final ChapterRef chapterRef;
  final List<PracticeQuestion> questions;
  final List<String> weakTopics;
  final ChapterRef? next;

  @override
  State<BossBattleScreen> createState() => _BossBattleScreenState();
}

class _BossBattleScreenState extends State<BossBattleScreen> {
  _Phase phase = _Phase.intro;
  int index = 0;
  int hearts = BossBattle.hearts;
  int left = 0;
  int? picked;
  bool timedOut = false;
  int newStars = 0;
  bool firstWin = false;
  final missedTopics = <String>{};
  Timer? _timer;

  PracticeQuestion get q => widget.questions[index];
  bool get answered => picked != null || timedOut;
  int get seconds => BossBattle.secondsFor(widget.chapterRef.classNo, q);

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _begin() {
    setState(() {
      phase = _Phase.fight;
      index = 0;
      hearts = BossBattle.hearts;
      missedTopics.clear();
      newStars = 0;
    });
    _ask();
  }

  void _ask() {
    _timer?.cancel();
    setState(() {
      picked = null;
      timedOut = false;
      left = seconds;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || answered) return;
      if (left <= 1) {
        _timer?.cancel();
        setState(() {
          left = 0;
          timedOut = true;
        });
        _lose(given: '(time ran out)');
      } else {
        setState(() => left--);
      }
    });
  }

  void _pick(int i) {
    if (answered) return;
    _timer?.cancel();
    setState(() => picked = i);
    if (i == q.answer) {
      _record(true, q.options[i]);
    } else {
      _lose(given: q.options[i]);
    }
  }

  void _lose({required String given}) {
    setState(() {
      hearts--;
      if (q.topic.isNotEmpty) missedTopics.add(q.topic);
    });
    _record(false, given);
  }

  /// The chapter's own questions count in the progress tracker and Revise,
  /// like any practice. Questions made here for the battle don't.
  void _record(bool correct, String given) {
    if (q.id.startsWith(BossBattle.madePrefix)) return;
    try {
      context.read<ProgressService>().recordPractice(q, correct: correct, given: given);
    } catch (_) {}
  }

  Future<void> _next() async {
    if (hearts <= 0) return _finish(false);
    if (index + 1 >= widget.questions.length) return _finish(true);
    setState(() => index++);
    _ask();
  }

  Future<void> _finish(bool won) async {
    _timer?.cancel();
    final id = widget.chapterRef.chapter.id;
    var add = 0;
    var first = false;
    try {
      final rewards = context.read<RewardsService>();
      first = won && !rewards.bossBeaten(id);
      add = await rewards.bossResult(id,
          won: won, heartsLeft: hearts, starsForWin: BossBattle.starsFor(hearts));
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      newStars = add;
      firstWin = first;
      phase = won ? _Phase.won : _Phase.lost;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final r = widget.chapterRef;
    Widget body;
    switch (phase) {
      case _Phase.intro:
        body = _intro(t);
      case _Phase.fight:
        body = _fight(t);
      case _Phase.won:
        body = _won(t);
      case _Phase.lost:
        body = _lost(t);
    }
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(r.chapter.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text('Boss battle · ${r.levelLabel} ${r.subject.name}',
              style: t.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
        actions: [
          if (phase == _Phase.fight)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: Text(
                  List.generate(BossBattle.hearts, (k) => k < hearts ? '❤️' : '🤍').join(),
                  key: const ValueKey('boss-hearts'),
                  style: const TextStyle(fontSize: 18),
                ),
              ),
            ),
        ],
      ),
      body: Readable(
        maxWidth: 760,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [body]),
      ),
    );
  }

  Widget _intro(ThemeData t) {
    final n = widget.questions.length;
    final secs = n == 0 ? 0 : BossBattle.secondsFor(widget.chapterRef.classNo, widget.questions.first);
    final best = context.read<RewardsService>().boss(widget.chapterRef.chapter.id);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF3D1C5C), Color(0xFF8E2C48)]),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(children: [
          const Text('🐉', style: TextStyle(fontSize: 64)),
          Text('The chapter boss is waiting',
              textAlign: TextAlign.center,
              style: t.textTheme.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(
            '$n questions · ${BossBattle.hearts} hearts · about $secs seconds each',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
          if (best != null && best.wins > 0) ...[
            const SizedBox(height: 6),
            Text('👑 Beaten ${best.wins} ${best.wins == 1 ? 'time' : 'times'}, best with ${best.bestHearts} hearts left',
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
          ],
        ]),
      ),
      const SizedBox(height: 12),
      TeacherSays(
        text: widget.weakTopics.isEmpty
            ? 'Answer every question before the time runs out. A wrong answer or running out of time costs a heart. '
                'Keep one heart to the end and the boss is beaten.'
            : 'I put in extra questions on what you found hard: ${widget.weakTopics.join(', ')}. '
                'A wrong answer or running out of time costs a heart.',
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
        onPressed: n == 0 ? null : _begin,
        icon: const Icon(Icons.bolt),
        label: const Text('Start the battle'),
      ),
    ]);
  }

  Widget _fight(ThemeData t) {
    final cs = t.colorScheme;
    final total = seconds;
    final right = picked == q.answer;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Text('Question ${index + 1} of ${widget.questions.length}', style: t.textTheme.labelLarge),
        const Spacer(),
        Icon(Icons.timer_outlined, size: 18, color: left <= 5 ? cs.error : null),
        const SizedBox(width: 4),
        Text('$left s',
            key: const ValueKey('boss-timer'),
            style: t.textTheme.labelLarge?.copyWith(color: left <= 5 ? cs.error : null)),
      ]),
      const SizedBox(height: 6),
      LinearProgressIndicator(
        value: total == 0 ? 0 : left / total,
        minHeight: 8,
        borderRadius: BorderRadius.circular(4),
        color: left <= 5 ? cs.error : null,
      ),
      const SizedBox(height: 14),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(q.q, style: t.textTheme.titleMedium),
        ),
      ),
      const SizedBox(height: 8),
      for (var i = 0; i < q.options.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _OptionButton(
            text: q.options[i],
            state: !answered
                ? 0
                : (i == q.answer ? 1 : (i == picked ? 2 : 0)),
            onTap: answered ? null : () => _pick(i),
          ),
        ),
      if (answered) ...[
        const SizedBox(height: 4),
        Card(
          color: right ? const Color(0xFFDFF5E1) : const Color(0xFFFDE2E1),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                right ? 'Hit! ⚔️' : (timedOut ? 'Time is up. You lose a heart.' : 'Ouch, the boss hit back. You lose a heart.'),
                style: t.textTheme.titleSmall?.copyWith(color: Colors.black87),
              ),
              if (q.explain.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(q.explain, style: const TextStyle(color: Colors.black87)),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(14)),
          onPressed: _next,
          icon: Icon(hearts <= 0 || index + 1 >= widget.questions.length ? Icons.flag : Icons.arrow_forward),
          label: Text(hearts <= 0
              ? 'See how it went'
              : (index + 1 >= widget.questions.length ? 'Finish the battle' : 'Next question')),
        ),
      ],
    ]);
  }

  Widget _won(ThemeData t) {
    final next = widget.next;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 12),
      const Text('👑', textAlign: TextAlign.center, style: TextStyle(fontSize: 72)),
      Text('Boss beaten!', textAlign: TextAlign.center, style: t.textTheme.headlineSmall),
      const SizedBox(height: 4),
      Text(List.generate(BossBattle.hearts, (k) => k < hearts ? '❤️' : '🤍').join(' '),
          textAlign: TextAlign.center, style: const TextStyle(fontSize: 28)),
      if (newStars > 0) Text('+$newStars stars', textAlign: TextAlign.center, style: t.textTheme.titleMedium),
      const SizedBox(height: 8),
      TeacherSays(
        tone: 1,
        text: firstWin && next != null
            ? 'Brilliant! You beat the boss of ${widget.chapterRef.chapter.title}. '
                'The next world is open: ${next.chapter.no}. ${next.chapter.title}.'
            : (hearts >= BossBattle.hearts
                ? 'A flawless win, without losing a single heart!'
                : 'Well fought! Win with more hearts left to earn more stars.'),
      ),
      const SizedBox(height: 12),
      if (next != null)
        FilledButton.icon(
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
          onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
            builder: (_) => ChapterScreen(chapterRef: next),
          )),
          icon: const Icon(Icons.arrow_forward),
          label: Text('Study the next chapter: ${next.chapter.title}', maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: _begin, icon: const Icon(Icons.replay), label: const Text('Fight again')),
      const SizedBox(height: 8),
      TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Back')),
    ]);
  }

  Widget _lost(ThemeData t) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 12),
        const Text('💔', textAlign: TextAlign.center, style: TextStyle(fontSize: 64)),
        Text('The boss won this time', textAlign: TextAlign.center, style: t.textTheme.headlineSmall),
        const SizedBox(height: 8),
        TeacherSays(
          text: missedTopics.isEmpty
              ? 'Every battle makes you stronger. Look over the chapter and try again.'
              : 'Go over ${missedTopics.join(', ')} in the chapter, then come back and try again. '
                  'Questions you missed will also come back in Revise.',
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
          onPressed: _begin,
          icon: const Icon(Icons.refresh),
          label: const Text('Try again'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
            builder: (_) => ChapterScreen(chapterRef: widget.chapterRef, initialTab: 1),
          )),
          icon: const Icon(Icons.sticky_note_2_outlined),
          label: const Text('Go over the notes'),
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Back')),
      ]);
}

class _OptionButton extends StatelessWidget {
  const _OptionButton({required this.text, required this.state, required this.onTap});
  final String text;

  /// 0 plain, 1 the right answer, 2 the wrong one picked.
  final int state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = switch (state) {
      1 => const Color(0xFFBFE8C4),
      2 => const Color(0xFFF7C5C2),
      _ => cs.surfaceContainerHigh,
    };
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(children: [
            Expanded(
              child: Text(text,
                  style: TextStyle(color: state == 0 ? cs.onSurface : Colors.black87, fontSize: 15)),
            ),
            if (state == 1) const Icon(Icons.check_circle, color: Color(0xFF1B7F2E)),
            if (state == 2) const Icon(Icons.cancel, color: Color(0xFFB3261E)),
          ]),
        ),
      ),
    );
  }
}
