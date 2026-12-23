import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../widgets/teacher_avatar.dart';
import 'narrator.dart';
import 'play_models.dart';
import 'scene_visuals.dart';

/// A lesson video drawn and narrated in the app: scenes build up on a stage
/// while the teacher speaks, with captions, pause, replay and skip. It needs
/// no internet and no video files.
class ScenePlayer extends StatefulWidget {
  const ScenePlayer({
    super.key,
    required this.scenes,
    required this.colour,
    this.onFinished,
    this.autoplay = true,
    this.narrator,
  });
  final List<Scene> scenes;
  final Color colour;
  final VoidCallback? onFinished;
  final bool autoplay;

  /// Tests pass a muted narrator.
  final Narrator? narrator;

  @override
  State<ScenePlayer> createState() => ScenePlayerState();
}

class ScenePlayerState extends State<ScenePlayer> {
  late final Narrator _voice = widget.narrator ?? Narrator();
  int scene = 0;
  int line = 0;
  bool playing = false;
  bool speaking = false;
  bool captions = true;
  bool finished = false;
  int _run = 0;

  Scene get _s => widget.scenes[scene];

  @override
  void initState() {
    super.initState();
    if (widget.autoplay && widget.scenes.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) play();
      });
    }
  }

  @override
  void dispose() {
    _run++;
    _voice.dispose();
    super.dispose();
  }

  int get _reveal {
    final n = SceneVisual.parts(_s.visual);
    final lines = math.max(1, _s.say.length);
    final custom = _s.visual['reveal'];
    if (custom is List && line < custom.length) return (custom[line] as num).toInt();
    if (finished || (!playing && line >= lines - 1 && _sceneDone)) return n;
    return math.min(n, ((line + 1) * n / lines).ceil());
  }

  bool _sceneDone = false;

  Future<void> play() async {
    final my = ++_run;
    setState(() {
      playing = true;
      finished = false;
    });
    while (mounted && my == _run && scene < widget.scenes.length) {
      final lines = _s.say;
      while (mounted && my == _run && line < lines.length) {
        setState(() {
          speaking = true;
          _sceneDone = false;
        });
        await _voice.say(spoken(lines[line]));
        if (!mounted || my != _run) return;
        if (line < lines.length - 1) {
          setState(() => line++);
        } else {
          break;
        }
      }
      if (!mounted || my != _run) return;
      setState(() {
        speaking = false;
        _sceneDone = true;
      });
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (!mounted || my != _run) return;
      if (scene + 1 >= widget.scenes.length) {
        setState(() {
          playing = false;
          finished = true;
        });
        widget.onFinished?.call();
        return;
      }
      setState(() {
        scene++;
        line = 0;
      });
    }
  }

  Future<void> pause() async {
    _run++;
    await _voice.stop();
    if (mounted) {
      setState(() {
        playing = false;
        speaking = false;
      });
    }
  }

  Future<void> goTo(int s) async {
    final was = playing || finished;
    await pause();
    setState(() {
      scene = s.clamp(0, widget.scenes.length - 1);
      line = 0;
      finished = false;
      _sceneDone = false;
    });
    if (was) unawaited(play());
  }

  @override
  Widget build(BuildContext context) {
    if (widget.scenes.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context);
    final base = widget.colour;
    final dark = Color.lerp(base, Colors.black, 0.55)!;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        // On a phone the caption sits under the picture, so the picture gets
        // the whole stage; on wider screens it sits on the stage like a video.
        final narrow = w < 600;
        final h = narrow ? (w * 0.92).clamp(300.0, 460.0) : (w * 0.66).clamp(400.0, 560.0);
        final caption = Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          TeacherAvatar(size: narrow ? 52 : 62, mood: speaking ? AvatarMood.speaking : AvatarMood.idle),
          const SizedBox(width: 8),
          Expanded(
            child: AnimatedOpacity(
              opacity: captions ? 1 : 0,
              duration: const Duration(milliseconds: 250),
              child: Container(
                margin: EdgeInsets.only(bottom: narrow ? 0 : 10),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                    color: narrow ? Color.lerp(base, Colors.black, 0.7) : const Color(0xB3000000),
                    borderRadius: BorderRadius.circular(12)),
                child: Text(
                  _s.say.isEmpty ? '' : shown(_s.say[line.clamp(0, _s.say.length - 1)]),
                  style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.3),
                ),
              ),
            ),
          ),
        ]);
        final stage = ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Container(
            width: w,
            height: h,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [base, dark],
              ),
            ),
            child: Stack(children: [
              // Soft circles drift behind the scene.
              Positioned(right: -40, top: -40, child: _Blob(size: w * 0.45)),
              Positioned(left: -30, bottom: -60, child: _Blob(size: w * 0.35)),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                child: Column(children: [
                  Row(children: [
                    if (_s.tag.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                            color: const Color(0xFFFFC857), borderRadius: BorderRadius.circular(20)),
                        child: Text(_s.tag,
                            style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w800, fontSize: 12)),
                      ),
                    Expanded(
                      child: Text(_s.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700)),
                    ),
                    Text('${scene + 1}/${widget.scenes.length}',
                        style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  ]),
                  const SizedBox(height: 8),
                  Expanded(
                    child: LayoutBuilder(builder: (context, inner) {
                      return Center(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 500),
                          child: FittedBox(
                            key: ValueKey(scene),
                            fit: BoxFit.scaleDown,
                            child: SizedBox(
                              width: math.max(200, inner.maxWidth - 8),
                              child: SceneVisual(visual: _s.visual, reveal: _reveal),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                  if (!narrow) caption else const SizedBox(height: 12),
                ]),
              ),
            ]),
          ),
        );
        if (!narrow) return stage;
        return Column(mainAxisSize: MainAxisSize.min, children: [
          stage,
          const SizedBox(height: 8),
          caption,
        ]);
      }),
      const SizedBox(height: 6),
      // One segment per scene; tap a segment to jump there.
      Row(children: [
        for (var i = 0; i < widget.scenes.length; i++)
          Expanded(
            child: GestureDetector(
              onTap: () => goTo(i),
              child: Container(
                height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: i < scene || finished
                      ? base
                      : i == scene
                          ? base.withValues(alpha: 0.6)
                          : t.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
      ]),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(
          tooltip: 'Previous scene',
          onPressed: scene == 0 ? null : () => goTo(scene - 1),
          icon: const Icon(Icons.skip_previous),
        ),
        IconButton(
          tooltip: 'Replay this scene',
          onPressed: () => goTo(scene),
          icon: const Icon(Icons.replay),
        ),
        IconButton.filled(
          tooltip: playing ? 'Pause' : (finished ? 'Watch again' : 'Play'),
          onPressed: () {
            if (playing) {
              pause();
            } else if (finished) {
              goTo(0).then((_) {
                if (!playing) play();
              });
            } else {
              play();
            }
          },
          icon: Icon(playing ? Icons.pause : (finished ? Icons.replay_circle_filled : Icons.play_arrow)),
        ),
        IconButton(
          tooltip: 'Next scene',
          onPressed: scene >= widget.scenes.length - 1 ? null : () => goTo(scene + 1),
          icon: const Icon(Icons.skip_next),
        ),
        IconButton(
          tooltip: captions ? 'Hide captions' : 'Show captions',
          onPressed: () => setState(() => captions = !captions),
          icon: Icon(captions ? Icons.closed_caption : Icons.closed_caption_off),
        ),
        PopupMenuButton<double>(
          tooltip: 'Speed',
          icon: const Icon(Icons.speed),
          onSelected: (r) => setState(() => _voice.rate = r),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 0.38, child: Text('Slower')),
            PopupMenuItem(value: 0.47, child: Text('Normal')),
            PopupMenuItem(value: 0.56, child: Text('Faster')),
          ],
        ),
      ]),
    ]);
  }
}

/// A line may be written "what the caption shows||what the voice says", so
/// formulas read well on screen and sound right aloud.
String shown(String line) => line.split('||').first;
String spoken(String line) => line.contains('||') ? line.split('||')[1] : line;

class _Blob extends StatelessWidget {
  const _Blob({required this.size});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x14FFFFFF)),
      );
}
