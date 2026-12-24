import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../layout.dart';
import '../services/rewards_service.dart';
import '../widgets/teacher_avatar.dart';
import 'games.dart';
import 'narrator.dart';
import 'play_models.dart';
import 'scene_player.dart';

/// Best stars per level, kept on the phone.
class PlayProgress {
  static String _key(String lessonId) => 'play.v1.$lessonId';

  static Future<Map<String, int>> load(String lessonId) async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key(lessonId));
      if (raw == null) return {};
      return (jsonDecode(raw) as Map).map((k, v) => MapEntry('$k', (v as num).toInt()));
    } catch (_) {
      return {};
    }
  }

  /// Whether every level of the lesson has been won.
  static Future<bool> finished(String lessonId) async {
    try {
      final lesson = await PlayLibrary.load(lessonId);
      final stars = await load(lessonId);
      return lesson.levels.isNotEmpty && lesson.levels.every((l) => (stars[l.id] ?? 0) > 0);
    } catch (_) {
      return false;
    }
  }

  /// Saves [stars] if it beats the best so far and returns how many new
  /// stars that adds.
  static Future<int> record(String lessonId, String levelId, int stars) async {
    final all = await load(lessonId);
    final before = all[levelId] ?? 0;
    if (stars <= before) return 0;
    all[levelId] = stars;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key(lessonId), jsonEncode(all));
    } catch (_) {}
    return stars - before;
  }
}

/// The Play tab of a chapter: the story and the map of levels.
class PlayTab extends StatefulWidget {
  const PlayTab({super.key, required this.chapterId});
  final String chapterId;
  @override
  State<PlayTab> createState() => _PlayTabState();
}

class _PlayTabState extends State<PlayTab> {
  late final Future<PlayLesson> _lesson = PlayLibrary.load(widget.chapterId);
  Map<String, int> _stars = {};
  final _voice = Narrator();
  bool _telling = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _voice.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final s = await PlayProgress.load(widget.chapterId);
    if (mounted) setState(() => _stars = s);
  }

  Future<void> _tell(PlayLesson l) async {
    if (_telling) {
      await _voice.stop();
      setState(() => _telling = false);
      return;
    }
    setState(() => _telling = true);
    for (final line in l.story) {
      if (!_telling || !mounted) break;
      await _voice.say(line);
    }
    if (mounted) setState(() => _telling = false);
  }

  Future<void> _open(PlayLesson l, int i) async {
    await _voice.stop();
    if (mounted) setState(() => _telling = false);
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => LevelScreen(lesson: l, index: i),
    ));
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PlayLesson>(
      future: _lesson,
      builder: (context, snap) {
        if (snap.hasError) {
          return const Center(child: Text('This game lesson could not be opened.'));
        }
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final l = snap.data!;
        final t = Theme.of(context);
        final colour = Color(l.colour);
        final done = l.levels.where((x) => (_stars[x.id] ?? 0) > 0).length;
        final total = l.levels.fold<int>(0, (a, x) => a + (_stars[x.id] ?? 0));
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [colour, Color.lerp(colour, Colors.black, 0.45)!]),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(l.storyEmoji, style: const TextStyle(fontSize: 44)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(l.title,
                          style: t.textTheme.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                      Text(l.subtitle, style: t.textTheme.bodyMedium?.copyWith(color: Colors.white70)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  TeacherAvatar(size: 64, mood: _telling ? AvatarMood.speaking : AvatarMood.idle),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(l.story.join(' '),
                        style: t.textTheme.bodyMedium?.copyWith(color: Colors.white, height: 1.35)),
                  ),
                ]),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  FilledButton.tonalIcon(
                    onPressed: () => _tell(l),
                    icon: Icon(_telling ? Icons.stop : Icons.record_voice_over),
                    label: Text(_telling ? 'Stop' : 'Hear the story'),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFFC857), foregroundColor: Colors.black87),
                    onPressed: () {
                      final next = l.levels.indexWhere((x) => (_stars[x.id] ?? 0) == 0);
                      _open(l, next < 0 ? 0 : next);
                    },
                    icon: const Icon(Icons.sports_esports),
                    label: Text(done == 0 ? 'Start the game' : (done >= l.levels.length ? 'Play again' : 'Continue')),
                  ),
                  Text('⭐ $total / ${l.levels.length * 3}   ·   $done of ${l.levels.length} levels',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                ]),
              ]),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < l.levels.length; i++)
              _LevelTile(
                level: l.levels[i],
                number: i + 1,
                stars: _stars[l.levels[i].id] ?? 0,
                locked: i > 0 && (_stars[l.levels[i - 1].id] ?? 0) == 0,
                colour: colour,
                onTap: () => _open(l, i),
                last: i == l.levels.length - 1,
              ),
            Card(
              color: done >= l.levels.length ? const Color(0xFFFFF1D6) : null,
              child: ListTile(
                leading: Text(l.badgeEmoji, style: TextStyle(fontSize: 32, color: done >= l.levels.length ? null : Colors.grey)),
                title: Text(done >= l.levels.length ? 'Badge earned: ${l.badgeName}' : 'Badge: ${l.badgeName}',
                    style: done >= l.levels.length ? const TextStyle(color: Colors.black87) : null),
                subtitle: Text(
                    done >= l.levels.length
                        ? 'You finished every level of this chapter.'
                        : 'Finish all ${l.levels.length} levels to earn it.',
                    style: done >= l.levels.length ? const TextStyle(color: Colors.black54) : null),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _LevelTile extends StatelessWidget {
  const _LevelTile({
    required this.level,
    required this.number,
    required this.stars,
    required this.locked,
    required this.colour,
    required this.onTap,
    required this.last,
  });
  final PlayLevel level;
  final int number;
  final int stars;
  final bool locked;
  final Color colour;
  final VoidCallback onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 56,
          child: Column(children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: locked ? t.colorScheme.surfaceContainerHighest : (stars > 0 ? const Color(0xFFFFC857) : colour),
              ),
              child: Text(locked ? '🔒' : level.emoji, style: const TextStyle(fontSize: 24)),
            ),
            if (!last)
              Expanded(child: Container(width: 4, color: stars > 0 ? const Color(0xFFFFC857) : t.colorScheme.outlineVariant)),
          ]),
        ),
        Expanded(
          child: Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: locked ? null : onTap,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text('${level.boss ? 'Final challenge' : 'Level $number'}: ${level.title}',
                          style: t.textTheme.titleMedium),
                    ),
                    Text(List.generate(3, (k) => k < stars ? '⭐' : '☆').join(),
                        style: const TextStyle(fontSize: 16)),
                  ]),
                  const SizedBox(height: 2),
                  Text(level.goal, style: t.textTheme.bodySmall),
                  const SizedBox(height: 4),
                  Text(
                      locked
                          ? 'Finish the level before to open this one'
                          : '🎬 ${level.video.length} scene video  ·  🎮 ${_gameName(level.gameType)}',
                      style: t.textTheme.labelSmall),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

String _gameName(String type) => switch (type) {
      'sort' => 'sorting game',
      'order' => 'puzzle',
      'tree' => 'factor tree game',
      'balance' => 'balancing game',
      'input' => 'solve it',
      _ => 'challenge',
    };

enum _Phase { watch, play, won, lost }

/// One level: watch the video, then play the challenge with three hearts.
class LevelScreen extends StatefulWidget {
  const LevelScreen({super.key, required this.lesson, required this.index, this.narrator});
  final PlayLesson lesson;
  final int index;
  final Narrator? narrator;
  @override
  State<LevelScreen> createState() => _LevelScreenState();
}

class _LevelScreenState extends State<LevelScreen> {
  static const maxHearts = 3;
  late final Narrator _voice = widget.narrator ?? Narrator();
  _Phase phase = _Phase.watch;
  int hearts = maxHearts;
  int mistakes = 0;
  int stars = 0;
  int gameRun = 0;
  int newStars = 0;

  PlayLevel get level => widget.lesson.levels[widget.index];
  Color get colour => Color(widget.lesson.colour);

  @override
  void initState() {
    super.initState();
    if (level.video.isEmpty) phase = _Phase.play;
  }

  @override
  void dispose() {
    _voice.dispose();
    super.dispose();
  }

  void _mistake() {
    setState(() {
      mistakes++;
      hearts--;
      if (hearts <= 0) phase = _Phase.lost;
    });
  }

  Future<void> _win() async {
    final s = mistakes == 0 ? 3 : (mistakes <= 2 ? 2 : 1);
    setState(() {
      stars = s;
      phase = _Phase.won;
    });
    final add = await PlayProgress.record(widget.lesson.id, level.id, s);
    if (add > 0 && mounted) {
      try {
        await context.read<RewardsService>().addStars(add);
      } catch (_) {}
    }
    if (mounted) setState(() => newStars = add);
    await _voice.say(level.win);
  }

  void _retry({bool watch = false}) {
    setState(() {
      hearts = maxHearts;
      mistakes = 0;
      gameRun++;
      phase = watch && level.video.isNotEmpty ? _Phase.watch : _Phase.play;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final isLast = widget.index >= widget.lesson.levels.length - 1;
    Widget body;
    switch (phase) {
      case _Phase.watch:
        body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ScenePlayer(
            key: ValueKey('video$gameRun'),
            scenes: level.video,
            colour: colour,
            narrator: _voice,
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
            onPressed: () async {
              await _voice.stop();
              setState(() => phase = _Phase.play);
            },
            icon: const Icon(Icons.sports_esports),
            label: Text('Play the ${_gameName(level.gameType)}'),
          ),
        ]);
      case _Phase.play:
        body = buildGame(
          GameProps(game: level.game, onMistake: _mistake, onWin: _win, colour: colour),
          key: ValueKey('game$gameRun'),
        );
      case _Phase.lost:
        body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 20),
          const Text('💔', textAlign: TextAlign.center, style: TextStyle(fontSize: 56)),
          Text('Out of hearts this time', textAlign: TextAlign.center, style: t.textTheme.headlineSmall),
          const SizedBox(height: 8),
          const TeacherSays(
              text: 'Mistakes are how we learn. Watch the video once more, or try the game again. '
                  'You keep everything you learned.'),
          const SizedBox(height: 10),
          if (level.video.isNotEmpty)
            OutlinedButton.icon(
                onPressed: () => _retry(watch: true), icon: const Icon(Icons.ondemand_video), label: const Text('Watch again')),
          const SizedBox(height: 8),
          FilledButton.icon(onPressed: _retry, icon: const Icon(Icons.refresh), label: const Text('Try again')),
        ]);
      case _Phase.won:
        body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 16),
          Text(level.boss ? widget.lesson.badgeEmoji : '🎉', textAlign: TextAlign.center, style: const TextStyle(fontSize: 60)),
          Text(level.boss ? 'Badge earned: ${widget.lesson.badgeName}!' : 'Level complete!',
              textAlign: TextAlign.center, style: t.textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(List.generate(3, (k) => k < stars ? '⭐' : '☆').join(' '),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 34)),
          if (newStars > 0)
            Text('+$newStars stars', textAlign: TextAlign.center, style: t.textTheme.titleMedium),
          const SizedBox(height: 8),
          TeacherSays(text: level.win, tone: 1),
          const SizedBox(height: 10),
          if (!isLast)
            FilledButton.icon(
              style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
              onPressed: () async {
                await _voice.stop();
                if (!context.mounted) return;
                Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
                  builder: (_) => LevelScreen(lesson: widget.lesson, index: widget.index + 1),
                ));
              },
              icon: const Icon(Icons.arrow_forward),
              label: Text('Next: ${widget.lesson.levels[widget.index + 1].title}'),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: () => _retry(), icon: const Icon(Icons.replay), label: const Text('Play this level again')),
          const SizedBox(height: 8),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Back to the map')),
        ]);
    }
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${level.emoji} ${level.title}', maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(
              phase == _Phase.watch
                  ? 'Watch the lesson'
                  : (level.boss ? 'Final challenge' : 'Level ${widget.index + 1} of ${widget.lesson.levels.length}'),
              style: t.textTheme.bodySmall),
        ]),
        actions: [
          if (phase == _Phase.play || phase == _Phase.lost)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: Text(List.generate(maxHearts, (k) => k < hearts ? '❤️' : '🤍').join(),
                    style: const TextStyle(fontSize: 18)),
              ),
            ),
        ],
      ),
      body: Readable(
        maxWidth: 820,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
          if (phase == _Phase.play && level.goal.isNotEmpty)
            Text(level.goal, style: t.textTheme.bodySmall),
          body,
        ]),
      ),
    );
  }
}
