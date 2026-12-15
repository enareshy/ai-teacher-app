import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/catalogue.dart';
import '../models/practice.dart';
import '../offline/answer_matcher.dart';
import '../services/progress_service.dart';
import '../services/rewards_service.dart';
import 'quiz_runner.dart';

enum NotesMode { cards, map, list }

const _cardColors = <(Color, Color)>[
  (Color(0xFF5B5BD6), Color(0xFF8E7CF0)),
  (Color(0xFF0E8A7E), Color(0xFF3CC3A8)),
  (Color(0xFFE0622B), Color(0xFFF4A340)),
  (Color(0xFFC2367A), Color(0xFFEF6FA4)),
  (Color(0xFF2A6FDB), Color(0xFF55B2F2)),
  (Color(0xFF7A4BC9), Color(0xFFB27BEA)),
  (Color(0xFF3B8D2F), Color(0xFF8BC34A)),
  (Color(0xFFB5462F), Color(0xFFE57E5C)),
];

const _ideaIcons = <IconData>[
  Icons.lightbulb_outline,
  Icons.auto_awesome,
  Icons.psychology_outlined,
  Icons.calculate_outlined,
  Icons.science_outlined,
  Icons.rocket_launch_outlined,
  Icons.extension_outlined,
  Icons.explore_outlined,
];

/// The notes as bright cards that the student swipes through like stories:
/// the summary first, then one card per key idea with its picture-in-words,
/// and a quick win at the end.
class NoteCards extends StatefulWidget {
  const NoteCards({
    super.key,
    required this.notes,
    required this.chapterId,
    required this.title,
    required this.controller,
    required this.hindi,
    required this.learned,
    required this.quickWinBest,
    required this.quickWinDone,
    required this.onQuickWin,
    required this.onLearn,
    required this.onPage,
    this.about = false,
  });
  final StudyNotes notes;

  /// The notes are not the AI teacher's own (demo or from ready answers).
  final bool about;
  final String chapterId;
  final String title;
  final PageController controller;
  final bool hindi;
  final Set<int> learned;
  final int quickWinBest;
  final bool quickWinDone;
  final VoidCallback onQuickWin;
  final void Function(int idea) onLearn;
  final void Function(int page) onPage;

  @override
  State<NoteCards> createState() => _NoteCardsState();
}

class _NoteCardsState extends State<NoteCards> {
  int _page = 0;

  int get _count => widget.notes.ideas.length + 2;

  void _go(int delta) {
    final p = (_page + delta).clamp(0, _count - 1);
    widget.controller.animateToPage(p, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  @override
  void initState() {
    super.initState();
    if (widget.controller.hasClients) _page = widget.controller.page?.round() ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.notes;
    return Column(children: [
      // Story-style progress bars, one per card.
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
        child: Row(children: [
          for (var i = 0; i < _count; i++)
            Expanded(
              child: Container(
                height: 4,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  color: i <= _page
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
            ),
        ]),
      ),
      Expanded(
        child: Row(children: [
          IconButton(
            tooltip: 'Previous card',
            onPressed: _page == 0 ? null : () => _go(-1),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: PageView.builder(
              controller: widget.controller,
              itemCount: _count,
              onPageChanged: (p) {
                setState(() => _page = p);
                widget.onPage(p);
              },
              itemBuilder: (context, p) {
                if (p == 0) return _SummaryCard(notes: n, title: widget.title, hindi: widget.hindi, about: widget.about);
                if (p == _count - 1) {
                  return _QuickWinCard(
                    best: widget.quickWinBest,
                    doneToday: widget.quickWinDone,
                    learned: widget.learned.length,
                    total: n.ideas.length,
                    onStart: widget.onQuickWin,
                  );
                }
                final i = p - 1;
                return _IdeaCard(
                  index: i,
                  total: n.ideas.length,
                  label: n.label(i),
                  text: widget.hindi ? n.hiIdeas[i] : n.ideas[i],
                  visual: n.visual(i),
                  learned: widget.learned.contains(i),
                  hindi: widget.hindi,
                  onLearn: () {
                    widget.onLearn(i);
                    if (p < _count - 1) {
                      Future.delayed(const Duration(milliseconds: 450), () {
                        if (mounted && widget.controller.hasClients) _go(1);
                      });
                    }
                  },
                );
              },
            ),
          ),
          IconButton(
            tooltip: 'Next card',
            onPressed: _page >= _count - 1 ? null : () => _go(1),
            icon: const Icon(Icons.chevron_right),
          ),
        ]),
      ),
      const SizedBox(height: 8),
    ]);
  }
}

class _CardShell extends StatelessWidget {
  const _CardShell({required this.colors, required this.child});
  final (Color, Color) colors;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [colors.$1, colors.$2],
                ),
              ),
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: Colors.white),
                child: IconTheme.merge(
                  data: const IconThemeData(color: Colors.white),
                  child: SingleChildScrollView(padding: const EdgeInsets.all(22), child: child),
                ),
              ),
            ),
          ),
        ),
      );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.notes, required this.title, required this.hindi, this.about = false});
  final bool about;
  final StudyNotes notes;
  final String title;
  final bool hindi;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return _CardShell(
      colors: (const Color(0xFF283593), const Color(0xFF5C6BC0)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.menu_book_rounded, size: 40),
        const SizedBox(height: 10),
        Text(title, style: t.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(about ? 'About these notes' : (hindi ? 'एक मिनट में' : 'In one minute'), style: t.labelLarge?.copyWith(color: Colors.white70)),
        const SizedBox(height: 12),
        Text(hindi ? notes.hiSummary! : notes.summary,
            style: t.titleMedium?.copyWith(color: Colors.white, height: 1.4)),
        const SizedBox(height: 18),
        Text(hindi ? 'आगे देखने के लिए स्वाइप करें →' : 'Swipe to see ${notes.ideas.length} key ideas →',
            style: t.bodyMedium?.copyWith(color: Colors.white70)),
      ]),
    );
  }
}

class _IdeaCard extends StatelessWidget {
  const _IdeaCard({
    required this.index,
    required this.total,
    required this.label,
    required this.text,
    required this.visual,
    required this.learned,
    required this.hindi,
    required this.onLearn,
  });
  final int index;
  final int total;
  final String label;
  final String text;
  final String? visual;
  final bool learned;
  final bool hindi;
  final VoidCallback onLearn;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final colors = _cardColors[index % _cardColors.length];
    return _CardShell(
      colors: colors,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: Colors.white24,
            child: Icon(_ideaIcons[index % _ideaIcons.length], size: 26),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(hindi ? 'मुख्य बात ${index + 1} / $total' : 'Key idea ${index + 1} of $total',
                  style: t.labelMedium?.copyWith(color: Colors.white70)),
              Text(label, style: t.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.bold)),
            ]),
          ),
          if (learned) const Icon(Icons.verified, size: 28),
        ]),
        const SizedBox(height: 16),
        Text(text, style: t.titleMedium?.copyWith(color: Colors.white, height: 1.4)),
        if (visual != null) ...[
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white38),
            ),
            child: Text(
              visual!,
              textAlign: TextAlign.center,
              style: t.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w600, height: 1.45),
            ),
          ),
        ],
        const SizedBox(height: 20),
        Align(
          alignment: Alignment.centerRight,
          child: learned
              ? const Chip(
                  avatar: Icon(Icons.check, size: 18),
                  label: Text('Learned'),
                )
              : FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: colors.$1),
                  onPressed: onLearn,
                  icon: const Icon(Icons.star_rounded),
                  label: const Text('Got it'),
                ),
        ),
      ]),
    );
  }
}

class _QuickWinCard extends StatelessWidget {
  const _QuickWinCard({
    required this.best,
    required this.doneToday,
    required this.learned,
    required this.total,
    required this.onStart,
  });
  final int best;
  final bool doneToday;
  final int learned;
  final int total;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return _CardShell(
      colors: (const Color(0xFFF57C00), const Color(0xFFFFB300)),
      child: Column(children: [
        const Icon(Icons.bolt, size: 56),
        const SizedBox(height: 8),
        Text('Quick win', style: t.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text(
          'Answer 3 quick questions. Each right answer earns a star, and all 3 right earns 2 more.',
          textAlign: TextAlign.center,
          style: t.titleMedium?.copyWith(color: Colors.white),
        ),
        const SizedBox(height: 8),
        Text('You learned $learned of $total ideas in this chapter.',
            textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: Colors.white70)),
        if (best > 0)
          Text('Your best quick win here: $best of 3.',
              textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: Colors.white70)),
        if (doneToday)
          Text('You already earned today\'s quick-win stars here. Play again for practice.',
              textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: Colors.white70)),
        const SizedBox(height: 18),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFFE65100)),
          onPressed: onStart,
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Start quick win'),
        ),
      ]),
    );
  }
}

/// The chapter as a map: the chapter in the middle and its key ideas around
/// it. Ideas fill in with colour as the student learns them.
class MindMap extends StatelessWidget {
  const MindMap({
    super.key,
    required this.title,
    required this.notes,
    required this.learned,
    required this.onOpen,
    required this.onQuickWin,
  });
  final String title;
  final StudyNotes notes;
  final Set<int> learned;
  final void Function(int idea) onOpen;
  final VoidCallback onQuickWin;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final n = notes.ideas.length;
    final done = learned.where((i) => i < n).length;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        child: Row(children: [
          Expanded(
            child: Text(
              done >= n
                  ? 'Map complete! You learned every key idea.'
                  : 'You learned $done of $n ideas. Tap an idea to open its card.',
              style: t.textTheme.bodyMedium,
            ),
          ),
          TextButton.icon(onPressed: onQuickWin, icon: const Icon(Icons.bolt), label: const Text('Quick win')),
        ]),
      ),
      Expanded(
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth;
          final h = box.maxHeight;
          final nodeW = math.min(140.0, w / 3.2);
          const nodeH = 54.0;
          final center = Offset(w / 2, h / 2);
          final rx = math.max(40.0, w / 2 - nodeW / 2 - 8);
          final ry = math.max(40.0, h / 2 - nodeH / 2 - 8);
          final points = [
            for (var i = 0; i < n; i++)
              center +
                  Offset(math.cos(-math.pi / 2 + 2 * math.pi * i / n) * rx,
                      math.sin(-math.pi / 2 + 2 * math.pi * i / n) * ry)
          ];
          final hub = math.min(120.0, math.min(w, h) / 3);
          return Stack(children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _MapLines(
                  center: center,
                  points: points,
                  learned: learned,
                  on: cs.primary,
                  off: cs.outlineVariant,
                ),
              ),
            ),
            Positioned(
              left: center.dx - hub / 2,
              top: center.dy - hub / 2,
              width: hub,
              height: hub,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(colors: [Color(0xFF283593), Color(0xFF5C6BC0)]),
                  boxShadow: [BoxShadow(color: cs.shadow.withValues(alpha: 0.2), blurRadius: 8)],
                ),
                padding: const EdgeInsets.all(10),
                alignment: Alignment.center,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(title,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.labelLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.bold)),
                  Text('$done/$n', style: t.textTheme.labelSmall?.copyWith(color: Colors.white70)),
                ]),
              ),
            ),
            for (var i = 0; i < n; i++)
              Positioned(
                left: points[i].dx - nodeW / 2,
                top: points[i].dy - nodeH / 2,
                width: nodeW,
                height: nodeH,
                child: _MapNode(
                  label: notes.label(i),
                  learned: learned.contains(i),
                  color: _cardColors[i % _cardColors.length].$1,
                  onTap: () => onOpen(i),
                ),
              ),
          ]);
        }),
      ),
    ]);
  }
}

class _MapNode extends StatelessWidget {
  const _MapNode({required this.label, required this.learned, required this.color, required this.onTap});
  final String label;
  final bool learned;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Material(
      color: learned ? color : t.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: color, width: 2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(children: [
            Icon(learned ? Icons.check_circle : Icons.circle_outlined,
                size: 16, color: learned ? Colors.white : color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.textTheme.labelMedium?.copyWith(
                  color: learned ? Colors.white : t.colorScheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _MapLines extends CustomPainter {
  _MapLines({required this.center, required this.points, required this.learned, required this.on, required this.off});
  final Offset center;
  final List<Offset> points;
  final Set<int> learned;
  final Color on;
  final Color off;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < points.length; i++) {
      final paint = Paint()
        ..color = learned.contains(i) ? on : off
        ..strokeWidth = learned.contains(i) ? 4 : 2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final mid = Offset((center.dx + points[i].dx) / 2, (center.dy + points[i].dy) / 2);
      final bend = Offset(mid.dx + (points[i].dy - center.dy) * 0.12, mid.dy - (points[i].dx - center.dx) * 0.12);
      final path = Path()
        ..moveTo(center.dx, center.dy)
        ..quadraticBezierTo(bend.dx, bend.dy, points[i].dx, points[i].dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_MapLines old) =>
      old.center != center || old.learned.length != learned.length || old.points.length != points.length || old.on != on;
}

/// Three questions for a quick win: the chapter's own practice questions
/// first, then questions made on the device from its ready answers, then from
/// the key ideas of the notes. A new mix each day.
List<PracticeQuestion> quickWinQuestions({
  required String chapterId,
  required List<PracticeQuestion> bundled,
  required List<ReadyAnswer> ready,
  StudyNotes? notes,
  DateTime? now,
}) {
  final day = now ?? DateTime.now();
  final rand = math.Random(day.year * 1000 + day.month * 40 + day.day + chapterId.hashCode);
  if (bundled.length >= 3) return (List.of(bundled)..shuffle(rand)).take(3).toList();

  String first(String a) {
    final m = RegExp(r'^(.+?[.!?])(\s|$)').firstMatch(a.trim());
    final s = m?.group(1) ?? a.trim();
    return s.length > 140 ? '${s.substring(0, 137)}…' : s;
  }

  final made = <PracticeQuestion>[];
  if (ready.length >= 4) {
    final pool = List.of(ready)..shuffle(rand);
    for (final a in pool.take(3)) {
      final wrong = (ready.where((b) => b.q != a.q).toList()..shuffle(rand)).take(3).map((b) => first(b.a));
      final opts = [first(a.a), ...wrong]..shuffle(rand);
      made.add(PracticeQuestion(
        id: 'quickwin.$chapterId.${a.q.hashCode.toUnsigned(32)}',
        chapterId: chapterId,
        q: a.q,
        options: opts,
        answer: opts.indexOf(first(a.a)),
        hint: 'Think about what the chapter says about this.',
        explain: first(a.a),
      ));
    }
    return made;
  }
  final n = notes;
  if (n != null && n.ideas.length >= 4) {
    final order = List.generate(n.ideas.length, (i) => i)..shuffle(rand);
    for (final i in order.take(3)) {
      final wrong = (order.where((j) => j != i).toList()..shuffle(rand)).take(3).map(n.label);
      final opts = [n.label(i), ...wrong]..shuffle(rand);
      made.add(PracticeQuestion(
        id: 'quickwin.$chapterId.idea$i',
        chapterId: chapterId,
        q: 'Which key idea is this about?\n\n${n.ideas[i]}',
        options: opts,
        answer: opts.indexOf(n.label(i)),
        hint: 'Look at the cards in the Notes tab.',
        explain: n.ideas[i],
      ));
    }
  }
  return made;
}

/// A 3-question challenge that earns stars once a day per chapter.
class QuickWinScreen extends StatefulWidget {
  const QuickWinScreen({super.key, required this.chapterRef, required this.questions});
  final ChapterRef chapterRef;
  final List<PracticeQuestion> questions;

  @override
  State<QuickWinScreen> createState() => _QuickWinScreenState();
}

class _QuickWinScreenState extends State<QuickWinScreen> {
  int _right = 0;
  int? _stars;

  Future<void> _finish() async {
    final id = widget.chapterRef.chapter.id;
    final got = await context.read<RewardsService>().quickWin(id, _right);
    if (mounted) setState(() => _stars = got);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final stars = _stars;
    return Scaffold(
      appBar: AppBar(title: const Text('Quick win')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: stars == null
              ? QuizRunner(
                  questions: widget.questions,
                  onAnswered: (q, correct, given) async {
                    if (correct) _right++;
                    // The chapter's own questions also count for revision.
                    if (!q.id.startsWith('quickwin.')) {
                      await context.read<ProgressService>().recordPractice(q, correct: correct, given: given);
                    }
                  },
                  onFinished: _finish,
                )
              : ListView(padding: const EdgeInsets.all(24), children: [
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (var i = 0; i < 3; i++)
                      Icon(i < _right ? Icons.star_rounded : Icons.star_outline_rounded,
                          size: 56, color: Colors.amber),
                  ]),
                  const SizedBox(height: 12),
                  Text(
                    _right == 3
                        ? 'Perfect! All 3 right.'
                        : _right == 0
                            ? 'Good try. Look at the cards again and have another go.'
                            : 'Nice work: $_right of 3 right.',
                    textAlign: TextAlign.center,
                    style: t.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    stars > 0
                        ? 'You earned $stars stars.'
                        : 'Stars for a quick win come once a day per chapter. This one was for practice.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Back to notes')),
                ]),
        ),
      ),
    );
  }
}
