import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../layout.dart';
import '../models/catalogue.dart';
import '../screens/chapter_screen.dart';
import '../services/progress_service.dart';
import '../services/rewards_service.dart';
import 'boss.dart';
import 'boss_screen.dart';
import 'play_models.dart';
import 'play_screens.dart';

enum WorldState { locked, open, beaten }

/// One chapter on the map.
class ChapterWorld {
  ChapterWorld({required this.ref, required this.state, required this.hasBoss, required this.current});
  final ChapterRef ref;
  final WorldState state;

  /// Whether the chapter has enough questions for a boss battle.
  final bool hasBoss;

  /// The first world still to beat, where the student plays next.
  final bool current;
}

/// The rules of the chapter map: in each book, chapter 1 is open, and each
/// chapter opens when the one before it is finished. A chapter is finished
/// when its boss is beaten, its practice is mastered, or its Play game is won
/// to the end. A chapter with too few questions for a boss is finished once
/// it is read. The map is only a game: every chapter can still be studied
/// from the chapter list.
class ChapterMap {
  static bool finished(
    String chapterId, {
    required bool hasBoss,
    required RewardsService rewards,
    required ProgressService progress,
    Set<String> playDone = const {},
  }) =>
      rewards.bossBeaten(chapterId) ||
      playDone.contains(chapterId) ||
      progress.status(chapterId) == ChapterStatus.mastered ||
      (!hasBoss && progress.wasRead(chapterId));

  static List<ChapterWorld> worlds({
    required int classNo,
    required Subject subject,
    required Book book,
    required Catalogue cat,
    required RewardsService rewards,
    required ProgressService progress,
    Set<String> playDone = const {},
  }) {
    final out = <ChapterWorld>[];
    var open = true;
    var currentGiven = false;
    for (final c in book.chapters) {
      final boss = BossBattle.canFight(cat, c.id);
      final done = finished(c.id, hasBoss: boss, rewards: rewards, progress: progress, playDone: playDone);
      final state = done ? WorldState.beaten : (open ? WorldState.open : WorldState.locked);
      final current = !currentGiven && state == WorldState.open;
      if (current) currentGiven = true;
      out.add(ChapterWorld(
        ref: ChapterRef(classNo: classNo, subject: subject, book: book, chapter: c),
        state: state,
        hasBoss: boss,
        current: current,
      ));
      open = done;
    }
    return out;
  }
}

/// Opens the map of a subject.
void openChapterMap(BuildContext context, int classNo, Subject subject) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => ChapterMapScreen(classNo: classNo, subject: subject),
  ));
}

/// A subject as a map: each book is a path of chapter worlds, each guarded
/// by a boss.
class ChapterMapScreen extends StatefulWidget {
  const ChapterMapScreen({super.key, required this.classNo, required this.subject});
  final int classNo;
  final Subject subject;
  @override
  State<ChapterMapScreen> createState() => _ChapterMapScreenState();
}

class _ChapterMapScreenState extends State<ChapterMapScreen> {
  Set<String> _playDone = {};

  @override
  void initState() {
    super.initState();
    _loadPlay();
  }

  Future<void> _loadPlay() async {
    final done = <String>{};
    for (final b in widget.subject.books) {
      for (final c in b.chapters) {
        if (PlayLibrary.has(c.id) && await PlayProgress.finished(c.id)) done.add(c.id);
      }
    }
    if (mounted && done.isNotEmpty) setState(() => _playDone = done);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cat = context.read<Catalogue>();
    final rewards = context.watch<RewardsService>();
    final progress = context.watch<ProgressService>();
    final books = [
      for (final b in widget.subject.books)
        if (b.chapters.isNotEmpty)
          (
            book: b,
            worlds: ChapterMap.worlds(
              classNo: widget.classNo,
              subject: widget.subject,
              book: b,
              cat: cat,
              rewards: rewards,
              progress: progress,
              playDone: _playDone,
            )
          ),
    ];
    final all = [for (final b in books) ...b.worlds];
    final beaten = all.where((w) => w.state == WorldState.beaten).length;
    final crowns = all.where((w) => rewards.bossBeaten(w.ref.chapter.id)).length;
    return Scaffold(
      appBar: AppBar(title: Text('Class ${widget.classNo} · ${widget.subject.name} map')),
      body: Readable(
        maxWidth: 760,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF0B4F6C), Color(0xFF1F7A5A)]),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Text('🗺️', style: TextStyle(fontSize: 40)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('$beaten of ${all.length} worlds finished',
                        style: t.textTheme.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                  ),
                ]),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: all.isEmpty ? 0 : beaten / all.length,
                    minHeight: 10,
                    color: const Color(0xFFFFC857),
                    backgroundColor: Colors.white24,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Beat each chapter\'s boss to open the next world. 👑 $crowns ${crowns == 1 ? 'boss' : 'bosses'} beaten.',
                  style: const TextStyle(color: Colors.white),
                ),
              ]),
            ),
            for (final b in books) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 20, 4, 4),
                child: Text(b.book.title, style: t.textTheme.titleMedium),
              ),
              _WorldPath(worlds: b.worlds, onTap: (w) => _openWorld(context, w, b.worlds)),
            ],
            if (books.isEmpty)
              const Card(child: ListTile(title: Text('This subject has no chapter list yet.'))),
          ],
        ),
      ),
    );
  }

  void _openWorld(BuildContext context, ChapterWorld w, List<ChapterWorld> path) {
    final i = path.indexOf(w);
    final next = i + 1 < path.length ? path[i + 1].ref : null;
    final before = i > 0 ? path[i - 1].ref : null;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => _WorldSheet(
        world: w,
        before: before,
        onFight: () {
          Navigator.of(sheet).pop();
          openBossBattle(this.context, w.ref, next: next);
        },
        onStudy: () {
          Navigator.of(sheet).pop();
          Navigator.of(this.context).push(MaterialPageRoute<void>(builder: (_) => ChapterScreen(chapterRef: w.ref)));
        },
      ),
    );
  }
}

class _WorldSheet extends StatelessWidget {
  const _WorldSheet({required this.world, required this.before, required this.onFight, required this.onStudy});
  final ChapterWorld world;
  final ChapterRef? before;
  final VoidCallback onFight;
  final VoidCallback onStudy;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final r = world.ref;
    final rec = context.read<RewardsService>().boss(r.chapter.id);
    final locked = world.state == WorldState.locked;
    final String note;
    if (locked) {
      note = 'Finish world ${before?.chapter.no}, ${before?.chapter.title}, to open this one. '
          'You can still study this chapter any time.';
    } else if (!world.hasBoss) {
      note = 'This chapter has too few questions for a boss battle yet. Read it to open the next world.';
    } else if (rec != null && rec.wins > 0) {
      note = '👑 Boss beaten ${rec.wins} ${rec.wins == 1 ? 'time' : 'times'}, best with ${rec.bestHearts} '
          '${rec.bestHearts == 1 ? 'heart' : 'hearts'} left.';
    } else if (world.state == WorldState.beaten) {
      note = 'You finished this chapter. Beat its boss to win its crown.';
    } else {
      note = 'Study the chapter, then beat its boss: ${BossBattle.rounds} questions against the clock, '
          'with ${BossBattle.hearts} hearts.';
    }
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('World ${r.chapter.no}: ${r.chapter.title}', style: t.textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(note),
          const SizedBox(height: 14),
          if (world.hasBoss && !locked)
            FilledButton.icon(
              style: FilledButton.styleFrom(padding: const EdgeInsets.all(14)),
              onPressed: onFight,
              icon: const Icon(Icons.bolt),
              label: const Text('Fight the boss'),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onStudy,
            icon: const Icon(Icons.menu_book_outlined),
            label: const Text('Study the chapter'),
          ),
        ]),
      ),
    );
  }
}

/// A winding path of worlds drawn down the page.
class _WorldPath extends StatelessWidget {
  const _WorldPath({required this.worlds, required this.onTap});
  final List<ChapterWorld> worlds;
  final void Function(ChapterWorld) onTap;

  static const rowHeight = 124.0;
  static const node = 64.0;
  static const _xs = [0.5, 0.8, 0.5, 0.2];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      Offset centre(int i) => Offset(w * _xs[i % _xs.length], rowHeight * i + node / 2 + 8);
      return SizedBox(
        height: rowHeight * worlds.length,
        child: Stack(children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _PathPainter(
                points: [for (var i = 0; i < worlds.length; i++) centre(i)],
                done: [for (final x in worlds) x.state == WorldState.beaten],
                line: t.colorScheme.outlineVariant,
              ),
            ),
          ),
          for (var i = 0; i < worlds.length; i++)
            Positioned(
              left: (centre(i).dx - 80).clamp(0.0, w - 160),
              top: centre(i).dy - node / 2,
              width: 160,
              child: _WorldNode(world: worlds[i], onTap: () => onTap(worlds[i])),
            ),
        ]),
      );
    });
  }
}

class _WorldNode extends StatelessWidget {
  const _WorldNode({required this.world, required this.onTap});
  final ChapterWorld world;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final c = world.ref.chapter;
    final rewards = context.read<RewardsService>();
    final crown = rewards.bossBeaten(c.id);
    final Color fill;
    final String face;
    switch (world.state) {
      case WorldState.beaten:
        fill = const Color(0xFFFFC857);
        face = crown ? '👑' : '✅';
      case WorldState.open:
        fill = world.current ? const Color(0xFF1F7A5A) : cs.primary;
        face = '${c.no}';
      case WorldState.locked:
        fill = cs.surfaceContainerHighest;
        face = '🔒';
    }
    return Semantics(
      button: true,
      label: 'World ${c.no}, ${c.title}, ${world.state.name}',
      child: InkWell(
        key: ValueKey('world-${c.id}'),
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Stack(clipBehavior: Clip.none, children: [
            Container(
              width: _WorldPath.node,
              height: _WorldPath.node,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: fill,
                border: world.current ? Border.all(color: const Color(0xFFFFC857), width: 4) : null,
                boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black26, offset: Offset(0, 2))],
              ),
              child: Text(face,
                  style: TextStyle(
                      fontSize: face.length > 2 ? 22 : 26,
                      fontWeight: FontWeight.w800,
                      color: world.state == WorldState.open ? Colors.white : Colors.black87)),
            ),
            if (world.hasBoss && !crown)
              const Positioned(right: -6, top: -6, child: Text('🐉', style: TextStyle(fontSize: 20))),
          ]),
          const SizedBox(height: 4),
          // The label sits on a plate so the path behind it doesn't cross the words.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: t.scaffoldBackgroundColor, borderRadius: BorderRadius.circular(8)),
            child: Text(c.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.textTheme.labelMedium?.copyWith(
                    fontWeight: world.current ? FontWeight.w800 : FontWeight.w500,
                    color: world.state == WorldState.locked ? cs.onSurfaceVariant : null)),
          ),
        ]),
      ),
    );
  }
}

class _PathPainter extends CustomPainter {
  _PathPainter({required this.points, required this.done, required this.line});
  final List<Offset> points;
  final List<bool> done;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i + 1 < points.length; i++) {
      final a = points[i];
      final b = points[i + 1];
      final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(a.dx, mid.dy, mid.dx, mid.dy)
        ..quadraticBezierTo(b.dx, mid.dy, b.dx, b.dy);
      canvas.drawPath(
        path,
        Paint()
          ..color = done[i] ? const Color(0xFFFFC857) : line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_PathPainter old) => old.points != points || old.done.toString() != done.toString();
}
