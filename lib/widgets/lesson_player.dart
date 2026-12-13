import 'package:flutter_tts/flutter_tts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/catalogue.dart';
import '../offline/offline_teacher.dart';
import 'teacher_avatar.dart';

/// A spoken lesson: the avatar teaches the chapter's notes aloud, line by
/// line. It needs no internet, so it stands in for videos when offline.
class LessonPlayer extends StatefulWidget {
  const LessonPlayer({super.key, required this.chapterRef});
  final ChapterRef chapterRef;

  @override
  State<LessonPlayer> createState() => _LessonPlayerState();
}

class _LessonPlayerState extends State<LessonPlayer> {
  final _tts = FlutterTts();
  List<String> _lines = const [];
  int _at = 0;
  bool _playing = false;
  bool _speaking = false;

  @override
  void initState() {
    super.initState();
    final notes = context.read<OfflineTeacher>().notesFor(widget.chapterRef.chapter.id);
    if (notes != null) {
      _lines = [
        'Let\'s learn "${widget.chapterRef.chapter.title}".',
        ..._sentences(notes.summary),
        if (notes.ideas.isNotEmpty) 'Here are the key ideas.',
        ...notes.ideas,
        if (notes.quiz.isNotEmpty) 'Now check yourself. ${notes.quiz.first}',
        'Well done. Try the Practice tab next.',
      ];
    }
    _tts.setStartHandler(() => _set(speaking: true));
    _tts.setCompletionHandler(_next);
    _tts.setCancelHandler(() => _set(speaking: false));
    _tts.setErrorHandler((_) => _set(speaking: false, playing: false));
  }

  static List<String> _sentences(String s) => [
        for (final x in s.split(RegExp(r'(?<=[.!?])\s+')))
          if (x.trim().isNotEmpty) x.trim()
      ];

  void _set({bool? speaking, bool? playing}) {
    if (!mounted) return;
    setState(() {
      _speaking = speaking ?? _speaking;
      _playing = playing ?? _playing;
    });
  }

  Future<void> _speakCurrent() async {
    try {
      await _tts.setSpeechRate(0.46);
      await _tts.speak(_lines[_at]);
    } catch (_) {
      _set(speaking: false, playing: false);
    }
  }

  void _next() {
    if (!mounted) return;
    if (!_playing) {
      _set(speaking: false);
      return;
    }
    if (_at + 1 >= _lines.length) {
      setState(() {
        _speaking = false;
        _playing = false;
        _at = 0;
      });
      return;
    }
    setState(() => _at++);
    _speakCurrent();
  }

  Future<void> _toggle() async {
    if (_playing) {
      _set(playing: false);
      await _tts.stop();
    } else {
      _set(playing: true);
      await _speakCurrent();
    }
  }

  Future<void> _jump(int d) async {
    final n = (_at + d).clamp(0, _lines.length - 1);
    await _tts.stop();
    setState(() => _at = n);
    if (_playing) await _speakCurrent();
  }

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    if (_lines.isEmpty) {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.record_voice_over_outlined),
          title: Text('Spoken lesson'),
          subtitle: Text('Make study notes in the Notes tab (or download this class) and your teacher '
              'can teach this chapter aloud, even offline.'),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(children: [
          Row(children: [
            TeacherAvatar(size: 72, mood: _speaking ? AvatarMood.speaking : AvatarMood.idle),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Spoken lesson', style: t.textTheme.titleMedium),
                Text('Your teacher reads the chapter notes aloud. Works offline.',
                    style: t.textTheme.bodySmall),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: t.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(_lines[_at], style: t.textTheme.bodyLarge),
          ),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(
                tooltip: 'Previous', onPressed: _at == 0 ? null : () => _jump(-1), icon: const Icon(Icons.skip_previous)),
            IconButton.filled(
              tooltip: _playing ? 'Pause' : 'Play lesson',
              onPressed: _toggle,
              icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
            ),
            IconButton(
                tooltip: 'Next',
                onPressed: _at >= _lines.length - 1 ? null : () => _jump(1),
                icon: const Icon(Icons.skip_next)),
            const SizedBox(width: 8),
            Text('${_at + 1} / ${_lines.length}', style: t.textTheme.labelMedium),
          ]),
        ]),
      ),
    );
  }
}
