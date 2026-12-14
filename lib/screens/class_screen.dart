import 'package:flutter_tts/flutter_tts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/catalogue.dart';
import '../models/practice.dart';
import '../offline/lesson_plan.dart';
import '../offline/net_status.dart';
import '../offline/offline_teacher.dart';
import '../services/progress_service.dart';
import '../services/rewards_service.dart';
import '../services/teacher_api.dart';
import '../widgets/teacher_avatar.dart';
import 'chapter_screen.dart';
import '../layout.dart';

enum _Kind { talk, warmup, step, check, doubt, recap, done }

/// One moment of the class, in order.
class _Moment {
  _Moment(this.kind, {this.say = '', this.board = '', this.question, this.simpler = ''});
  final _Kind kind;
  final String say;
  final String board;
  final PracticeQuestion? question;
  final String simpler;
}

/// Builds the list of moments a class goes through: warm-up on the basics,
/// short steps each followed by a check, doubt pauses, recap and homework.
List<_Moment> _moments(LessonPlan p) {
  final out = <_Moment>[];
  if (p.warmup.isNotEmpty) {
    out.add(_Moment(_Kind.talk,
        say: 'Namaste! Before we start, let\'s warm up with '
            '${p.warmup.length == 1 ? 'one quick question' : '${p.warmup.length} quick questions'} on the basics.',
        board: 'Warm-up'));
    for (final q in p.warmup) {
      out.add(_Moment(_Kind.warmup, question: q, simpler: q.explain));
    }
  }
  final middle = (p.steps.length / 2).ceil();
  for (var i = 0; i < p.steps.length; i++) {
    final s = p.steps[i];
    out.add(_Moment(_Kind.step, say: s.say, board: s.board));
    if (s.check != null) out.add(_Moment(_Kind.check, question: s.check, simpler: s.simpler));
    if (p.steps.length > 3 && i + 1 == middle) {
      out.add(_Moment(_Kind.doubt, say: 'Let\'s pause. Do you have any doubt so far?'));
    }
  }
  out.add(_Moment(_Kind.doubt, say: 'That was the whole lesson. Any doubt before we recap?'));
  out.add(_Moment(_Kind.recap, say: 'Let\'s recap. ${p.recap}', board: 'Recap'));
  out.add(_Moment(_Kind.done));
  return out;
}

/// A guided class with the avatar teacher. Like a good classroom teacher it
/// checks the basics first, teaches in short steps, asks a quick question
/// after each step, stops for doubts, recaps and sets homework. Works offline
/// from the chapter's notes and practice questions.
class ClassScreen extends StatefulWidget {
  const ClassScreen({super.key, required this.chapterRef});
  final ChapterRef chapterRef;

  @override
  State<ClassScreen> createState() => _ClassScreenState();
}

class _ClassScreenState extends State<ClassScreen> {
  FlutterTts? _tts;
  bool _voice = true;
  bool _speaking = false;
  bool _loading = true;
  LessonPlan? _plan;
  List<_Moment> _list = const [];
  int _at = 0;

  // The current question.
  final Set<int> _wrong = {};
  bool _answered = false;
  bool _rightFirstTry = false;

  // Score for this class.
  int _right = 0;
  int _checks = 0;
  int _stars = 0;

  // The doubt pause.
  final _doubt = TextEditingController();
  String? _doubtAnswer;
  bool _asking = false;

  String get _id => widget.chapterRef.chapter.id;

  @override
  void initState() {
    super.initState();
    try {
      final tts = FlutterTts();
      tts.setStartHandler(() => _setSpeaking(true));
      tts.setCompletionHandler(() => _setSpeaking(false));
      tts.setCancelHandler(() => _setSpeaking(false));
      tts.setErrorHandler((_) => _setSpeaking(false));
      _tts = tts;
    } catch (_) {
      _tts = null;
    }
    _load();
  }

  void _setSpeaking(bool v) {
    if (mounted) setState(() => _speaking = v);
  }

  Future<void> _load() async {
    final teacher = context.read<OfflineTeacher>();
    final r = widget.chapterRef;
    final chapters = r.book.chapters;
    final i = chapters.indexWhere((c) => c.id == _id);
    final before = i > 0 ? teacher.questionsFor(chapters[i - 1].id) : const <PracticeQuestion>[];
    var plan = LessonPlan.build(
      chapter: r,
      notes: teacher.notesFor(_id),
      questions: teacher.questionsFor(_id),
      warmupPool: before,
    );
    final hasChecks = plan != null && plan.steps.any((s) => s.check != null);
    if (!hasChecks && context.read<NetStatus>().online) {
      plan = await context.read<TeacherApi>().lesson(r) ?? plan;
    }
    if (!mounted) return;
    setState(() {
      _plan = plan;
      _list = plan == null ? const [] : _moments(plan);
      _loading = false;
    });
    _speakMoment();
  }

  _Moment get _m => _list[_at];

  String _spoken(_Moment m) => switch (m.kind) {
        _Kind.warmup || _Kind.check => m.question!.q,
        _Kind.done => 'Well done! Class finished.',
        _ => m.say,
      };

  Future<void> _speak(String text) async {
    if (!_voice || _tts == null || text.isEmpty) return;
    try {
      await _tts!.stop();
      await _tts!.setSpeechRate(0.46);
      await _tts!.speak(text);
    } catch (_) {
      _setSpeaking(false);
    }
  }

  void _speakMoment() {
    if (_list.isNotEmpty) _speak(_spoken(_m));
  }

  Future<void> _next() async {
    if (_at + 1 >= _list.length) return;
    setState(() {
      _at++;
      _wrong.clear();
      _answered = false;
      _rightFirstTry = false;
      _doubt.clear();
      _doubtAnswer = null;
    });
    if (_m.kind == _Kind.done) await _finish();
    _speakMoment();
  }

  Future<void> _pick(int i) async {
    final q = _m.question!;
    if (_answered || _wrong.contains(i)) return;
    final firstTry = _wrong.isEmpty;
    final progress = context.read<ProgressService>();
    final rewards = context.read<RewardsService>();
    if (i == q.answer) {
      setState(() {
        _answered = true;
        _rightFirstTry = firstTry;
        if (firstTry) {
          _right++;
          _checks++;
          _stars += RewardsService.starPerCheck;
        }
      });
      if (firstTry) {
        await progress.recordPractice(q, correct: true, given: q.options[i]);
        await rewards.addStars(RewardsService.starPerCheck);
        _speak('Correct! ${q.explain}');
      } else {
        _speak('Yes, that\'s right now. ${q.explain}');
      }
    } else {
      setState(() {
        _wrong.add(i);
        if (!firstTry) _answered = true;
        if (firstTry) _checks++;
      });
      if (firstTry) {
        // A miss goes into Revise today, like any practice question.
        await progress.recordPractice(q, correct: false, given: q.options[i]);
        _speak(_m.kind == _Kind.warmup
            ? 'Not quite. Here is a quick refresher. ${_m.simpler} Try again.'
            : 'Not quite. Let me explain it another way. ${_m.simpler} Try once more.');
      } else {
        _speak('The right answer is ${q.answerText}. ${q.explain}');
      }
    }
  }

  Future<void> _ask() async {
    final question = _doubt.text.trim();
    if (question.isEmpty || _asking) return;
    setState(() => _asking = true);
    final r = widget.chapterRef;
    String answer = '';
    if (context.read<NetStatus>().online) {
      final reply = await context.read<TeacherApi>().ask(r, question, const []);
      if (!reply.offline && !reply.failed && !reply.demo) answer = reply.text;
    }
    if (answer.isEmpty && mounted) {
      final a = await context.read<OfflineTeacher>().answer(r, question);
      answer = a.found
          ? a.text
          : 'That is a good doubt. I need the internet to answer it fully. Ask it again in the Ask tab '
              'when you are online, and it will be answered there.';
    }
    if (!mounted) return;
    setState(() {
      _asking = false;
      _doubtAnswer = answer;
    });
    _speak(answer);
  }

  Future<void> _finish() async {
    final plan = _plan!;
    await context.read<ProgressService>().assignHomework(plan.homework);
    if (!mounted) return;
    final got = await context
        .read<RewardsService>()
        .finishClass(_id, plan.title, right: _right, checks: _checks);
    if (mounted) setState(() => _stars += got);
  }

  @override
  void dispose() {
    _tts?.stop().catchError((_) => null);
    _doubt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Class'),
          Text(widget.chapterRef.chapter.title,
              style: t.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Chip(
              avatar: const Icon(Icons.star_rounded, color: Colors.amber),
              label: Text('$_stars'),
              visualDensity: VisualDensity.compact,
            ),
          ),
          IconButton(
            tooltip: _voice ? 'Turn voice off' : 'Turn voice on',
            icon: Icon(_voice ? Icons.volume_up_outlined : Icons.volume_off_outlined),
            onPressed: () {
              setState(() => _voice = !_voice);
              if (!_voice) _tts?.stop().catchError((_) => null);
            },
          ),
        ],
        bottom: _list.isEmpty
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(4),
                child: LinearProgressIndicator(value: (_at + 1) / _list.length),
              ),
      ),
      body: Readable(child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _plan == null
              ? _NotReady(chapterRef: widget.chapterRef)
              : SafeArea(child: _body(t))),
    );
  }

  Widget _body(ThemeData t) {
    final m = _m;
    final q = m.question;
    final canGoOn = switch (m.kind) {
      _Kind.warmup || _Kind.check => _answered,
      _Kind.done => false,
      _ => !_asking,
    };
    return Column(children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TeacherAvatar(size: 64, mood: _asking ? AvatarMood.thinking : _speaking ? AvatarMood.speaking : AvatarMood.idle),
              const SizedBox(width: 12),
              Expanded(child: _Bubble(text: _bubbleText(m))),
            ]),
            const SizedBox(height: 14),
            if (m.board.isNotEmpty && m.kind != _Kind.done) _Board(text: m.board),
            if (q != null) ..._question(t, q),
            if (m.kind == _Kind.doubt) ..._doubtBox(t),
            if (m.kind == _Kind.recap) ..._recap(t),
            if (m.kind == _Kind.done) ..._done(t),
          ],
        ),
      ),
      if (m.kind != _Kind.done)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: canGoOn ? _next : null,
              icon: const Icon(Icons.arrow_forward),
              label: Text(switch (m.kind) {
                _Kind.doubt => _doubtAnswer == null ? 'No doubt, continue' : 'Continue',
                _Kind.recap => 'Finish class',
                _Kind.warmup || _Kind.check => _answered ? 'Next' : 'Pick an answer',
                _ => 'Next',
              }),
            ),
          ),
        ),
    ]);
  }

  String _bubbleText(_Moment m) {
    switch (m.kind) {
      case _Kind.warmup:
        return 'Warm-up question. Take your time.';
      case _Kind.check:
        return 'Quick check: did that make sense?';
      case _Kind.done:
        return 'Well done! You finished the class.';
      default:
        return m.say;
    }
  }

  List<Widget> _question(ThemeData t, PracticeQuestion q) {
    final cs = t.colorScheme;
    return [
      Text(q.q, style: t.textTheme.titleMedium),
      const SizedBox(height: 10),
      for (var i = 0; i < q.options.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.all(14),
              backgroundColor: _answered && i == q.answer
                  ? Colors.green.withValues(alpha: 0.15)
                  : _wrong.contains(i)
                      ? cs.errorContainer
                      : null,
            ),
            onPressed: _answered || _wrong.contains(i) ? null : () => _pick(i),
            child: Row(children: [
              Text('${String.fromCharCode(65 + i)}. ', style: const TextStyle(fontWeight: FontWeight.w700)),
              Expanded(child: Text(q.options[i])),
              if (_answered && i == q.answer) const Icon(Icons.check_circle, color: Colors.green),
              if (_wrong.contains(i)) Icon(Icons.cancel, color: cs.error),
            ]),
          ),
        ),
      if (_wrong.isNotEmpty && !_answered)
        _Note(
          icon: Icons.lightbulb_outline,
          title: _m.kind == _Kind.warmup ? 'Quick refresher' : 'Let me explain it another way',
          text: [
            if (_m.simpler.isNotEmpty) _m.simpler else if (q.hint.isNotEmpty) 'Hint: ${q.hint}',
            'Try once more.',
          ].join(' '),
        ),
      if (_answered)
        _Note(
          icon: _rightFirstTry ? Icons.star_rounded : Icons.info_outline,
          title: _rightFirstTry
              ? 'Correct! +${RewardsService.starPerCheck} star'
              : _wrong.length > 1
                  ? 'The answer is ${q.answerText}'
                  : 'Yes, that\'s right now',
          text: [
            q.explain,
            if (!_rightFirstTry) 'This question will come back in Revise today.',
          ].where((s) => s.isNotEmpty).join(' '),
        ),
    ];
  }

  List<Widget> _doubtBox(ThemeData t) => [
        TextField(
          controller: _doubt,
          minLines: 1,
          maxLines: 3,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => _ask(),
          decoration: InputDecoration(
            labelText: 'Type your doubt',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: 'Ask',
              icon: _asking
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send),
              onPressed: _ask,
            ),
          ),
        ),
        if (_doubtAnswer != null) ...[
          const SizedBox(height: 12),
          _Note(icon: Icons.school_outlined, title: 'Teacher', text: _doubtAnswer!),
        ],
      ];

  List<Widget> _recap(ThemeData t) => [
        const SizedBox(height: 4),
        Text('Key points', style: t.textTheme.titleMedium),
        const SizedBox(height: 6),
        for (final k in _plan!.keyPoints)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(padding: EdgeInsets.only(top: 3), child: Icon(Icons.check, size: 18)),
              const SizedBox(width: 8),
              Expanded(child: Text(k)),
            ]),
          ),
      ];

  List<Widget> _done(ThemeData t) {
    final rewards = context.watch<RewardsService>();
    final hw = _plan!.homework.length;
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            const Icon(Icons.emoji_events_outlined, size: 48, color: Colors.amber),
            const SizedBox(height: 6),
            Text('You earned $_stars stars in this class', style: t.textTheme.titleMedium),
            if (_checks > 0) Text('$_right of $_checks questions right on the first try'),
            const SizedBox(height: 6),
            Text('Total stars: ${rewards.stars} · Streak: ${rewards.streak} '
                'day${rewards.streak == 1 ? '' : 's'}'),
          ]),
        ),
      ),
      if (hw > 0)
        _Note(
          icon: Icons.assignment_outlined,
          title: 'Homework',
          text: '$hw question${hw == 1 ? '' : 's'} from this class will be in Revise today from tomorrow.',
        ),
      const SizedBox(height: 12),
      FilledButton.icon(
        icon: const Icon(Icons.quiz_outlined),
        label: const Text('Practise this chapter'),
        onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
            builder: (_) => ChapterScreen(chapterRef: widget.chapterRef, initialTab: 3))),
      ),
      const SizedBox(height: 8),
      OutlinedButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Back')),
    ];
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.colorScheme.surfaceContainerHighest,
        borderRadius: const BorderRadius.only(
          topRight: Radius.circular(14),
          bottomLeft: Radius.circular(14),
          bottomRight: Radius.circular(14),
        ),
      ),
      child: Text(text, style: t.textTheme.bodyLarge),
    );
  }
}

/// The board: the step's main line in large text.
class _Board extends StatelessWidget {
  const _Board({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(16)),
      child: Text(text,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: cs.onPrimaryContainer)),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: text.isEmpty ? null : Text(text),
        ),
      );
}

class _NotReady extends StatelessWidget {
  const _NotReady({required this.chapterRef});
  final ChapterRef chapterRef;

  @override
  Widget build(BuildContext context) => const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'This chapter\'s class isn\'t ready on this phone yet. Open the Notes tab to make study notes '
            '(needs the internet once), or download this class for offline use, then start the class again.',
            textAlign: TextAlign.center,
          ),
        ),
      );
}
