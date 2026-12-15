import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform, Uint8List;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../models/catalogue.dart';
import '../offline/net_status.dart';
import '../offline/ocr.dart';
import '../offline/offline_teacher.dart';
import '../offline/sync_service.dart';
import '../services/app_state.dart';
import '../services/progress_service.dart';
import '../services/teacher_api.dart';
import 'teacher_avatar.dart';

/// Chat and voice with the AI teacher about one chapter.
/// Speech-to-text and text-to-speech run on the phone itself.
class TeacherTab extends StatefulWidget {
  const TeacherTab({super.key, required this.chapterRef});
  final ChapterRef chapterRef;

  @override
  State<TeacherTab> createState() => _TeacherTabState();
}

class _TeacherTabState extends State<TeacherTab> with AutomaticKeepAliveClientMixin {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _speech = SpeechToText();
  final _tts = FlutterTts();
  final List<ChatTurn> _turns = [];
  bool _speechReady = false;
  bool _listening = false;
  bool _thinking = false;
  bool _speaking = false;
  double _level = 0;
  bool _onDeviceVoice = false;
  final Set<String> _shownAnswers = {};
  late final SyncService _sync;

  static const _suggestions = [
    'Teach me step by step',
    'Explain this chapter simply',
    'Give me the 5 key points',
    'Quiz me with 3 questions',
    'Explain with a real-life example',
  ];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _turns.add(ChatTurn(false,
        'Hello! I am your teacher for "${widget.chapterRef.chapter.title}". Ask me anything from this chapter, by typing or with the mic.'));
    _sync = context.read<SyncService>();
    _showSavedAnswers();
    _sync.addListener(_showSavedAnswers);
    _setupTts();
  }

  /// Answers to questions saved while offline, once the teacher has replied.
  void _showSavedAnswers() {
    final fresh = [
      for (final d in _sync.forChapter(widget.chapterRef.chapter.id))
        if (d.answered && !d.seen && !_shownAnswers.contains(d.id)) d
    ];
    if (fresh.isEmpty || !mounted) return;
    setState(() {
      for (final d in fresh) {
        _shownAnswers.add(d.id);
        _turns.add(ChatTurn(true, d.question, badge: d.hasPhoto ? 'Saved photo question' : 'Saved question'));
        _turns.add(ChatTurn(false, d.answer!, badge: 'Answer to your saved question'));
      }
    });
    _sync.markSeen(fresh);
    _scrollDown();
  }

  Future<void> _setupTts() async {
    try {
      // Offline, Android speaks only with voices installed on the phone.
      var lang = 'en-IN';
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        if (await _tts.isLanguageInstalled('en-IN') != true &&
            await _tts.isLanguageInstalled('en-US') == true) {
          lang = 'en-US';
        }
      }
      await _tts.setLanguage(lang);
      await _tts.setSpeechRate(0.48);
      await _tts.setPitch(1.05);
    } catch (_) {
      // Some browsers have no Indian English voice; the default voice is fine.
    }
    _tts.setStartHandler(() => _setSpeaking(true));
    _tts.setCompletionHandler(() => _setSpeaking(false));
    _tts.setCancelHandler(() => _setSpeaking(false));
    _tts.setErrorHandler((_) => _setSpeaking(false));
  }

  void _setSpeaking(bool v) {
    if (mounted) setState(() => _speaking = v);
  }

  @override
  void dispose() {
    _sync.removeListener(_showSavedAnswers);
    _tts.stop();
    _speech.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  AvatarMood get _mood {
    if (_listening) return AvatarMood.listening;
    if (_thinking) return AvatarMood.thinking;
    if (_speaking) return AvatarMood.speaking;
    return AvatarMood.idle;
  }

  /// Voice is a nice extra: if the computer's speech engine fails, the
  /// question and answer still go through.
  Future<void> _stopVoice() async {
    try {
      await _tts.stop();
    } catch (e) {
      debugPrint('Teacher voice: could not stop: $e');
    }
  }

  Future<void> _say(String text) async {
    try {
      await _tts.speak(_forSpeech(text));
    } catch (e) {
      debugPrint('Teacher voice: could not speak: $e');
    }
  }

  Future<void> _send([String? text]) async {
    final q = (text ?? _input.text).trim();
    if (q.isEmpty || _thinking) return;
    final api = context.read<TeacherApi>();
    final online = context.read<NetStatus>().online;
    final speak = context.read<AppState>().speakAnswers;
    final mistakes = [
      for (final m in context.read<ProgressService>().recentMistakes(widget.chapterRef.chapter.id))
        Mistake(question: m.question, given: m.given, correct: m.answer)
    ];
    await _stopVoice();
    final history = List<ChatTurn>.from(_turns.skip(1));
    setState(() {
      _turns.add(ChatTurn(true, q));
      _input.clear();
      _thinking = true;
    });
    _scrollDown();
    final reply = online
        ? await api.ask(widget.chapterRef, q, history, mistakes: mistakes)
        : TeacherReply('', offline: true);
    if (!mounted) return;
    final turn = reply.offline
        ? await _offlineTurn(q, noServer: reply.noServer)
        : ChatTurn(false, reply.text, demo: reply.demo);
    if (!mounted) return;
    setState(() {
      _thinking = false;
      _turns.add(turn);
    });
    _scrollDown();
    if (speak) await _say(turn.text);
  }

  /// Lets the student flag a wrong or unsuitable answer for a teacher to check.
  Future<void> _report(String question, String answer) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(title: Text('What is wrong with this answer?')),
          for (final (key, label) in const [
            ('wrong', 'It is wrong'),
            ('unclear', 'It is hard to understand'),
            ('unsafe', 'It is not suitable for students'),
            ('other', 'Something else'),
          ])
            ListTile(title: Text(label), onTap: () => Navigator.pop(c, key)),
        ]),
      ),
    );
    if (reason == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final sent = await context.read<TeacherApi>().reportAnswer(widget.chapterRef, question, answer, reason);
    messenger.showSnackBar(SnackBar(
        content: Text(sent
            ? 'Thank you. A teacher will check this answer.'
            : 'Could not send the report. Reports work once the teacher server is connected and you are online.')));
  }

  /// When the teacher server can't be reached: answer from what is on the
  /// phone, or save the question to send later.
  Future<ChatTurn> _offlineTurn(String q,
      {String? readFromPhoto, Uint8List? photo, String? mediaType, bool noServer = false}) async {
    final teacher = context.read<OfflineTeacher>();
    final sync = context.read<SyncService>();
    final ask = [q, ?readFromPhoto].where((x) => x.trim().isNotEmpty).join('\n');
    final a = await teacher.answer(widget.chapterRef, ask);
    final read = readFromPhoto == null
        ? ''
        : 'I read this in your photo: "${readFromPhoto.length > 160 ? '${readFromPhoto.substring(0, 160)}…' : readFromPhoto}"\n\n';
    if (photo != null) {
      await sync.queue(widget.chapterRef, q, image: photo, mediaType: mediaType);
      final saved = 'I have saved your photo and will send it to your teacher when you are back online.';
      if (a.found) {
        return ChatTurn(false, '$read${a.text}\n\n$saved',
            badge: 'Ready answer, offline', suggestions: a.suggestions);
      }
      return ChatTurn(false,
          '${read}I can\'t reach your teacher right now. $saved'
          '${a.suggestions.isEmpty ? '' : ' Meanwhile, these ready answers may help.'}',
          badge: 'Saved for later', suggestions: a.suggestions);
    }
    if (a.found) {
      return ChatTurn(false, a.text,
          badge: noServer ? 'Ready answer' : 'Ready answer, offline', suggestions: a.suggestions);
    }
    if (noServer) {
      // A test build with no teacher server: nothing to save for later.
      return ChatTurn(
        false,
        'The AI teacher isn\'t set up in this test app yet, so I can only answer from the ready '
        'answers saved in the app. '
        '${a.suggestions.isEmpty ? 'This chapter has no ready answers yet.' : 'Tap one of these questions to see its answer.'}'
        ' To ask me anything, add your own AI key in Settings, under Your AI accounts.',
        badge: 'Ready answers only',
        suggestions: a.suggestions,
      );
    }
    await sync.queue(widget.chapterRef, q);
    return ChatTurn(
      false,
      'I can\'t reach your teacher right now, so I have saved your question and will ask it '
      'as soon as you are back online.'
      '${a.suggestions.isEmpty ? '' : ' Meanwhile, these ready answers may help.'}',
      badge: 'Saved for later',
      suggestions: a.suggestions,
    );
  }

  /// Photo doubt: the student photographs a question or their working and the
  /// teacher explains it or spots the mistake.
  Future<void> _photoDoubt() async {
    if (_thinking) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Ask about a photo'),
              subtitle: Text('A question from your book, a worksheet, or your own working.'),
            ),
            // Windows has no camera picker; students choose a saved photo instead.
            if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows)
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Take a photo'),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    Uint8List bytes;
    String? path;
    try {
      final file = await ImagePicker()
          .pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 80);
      if (file == null) return;
      bytes = await file.readAsBytes();
      path = kIsWeb ? null : file.path;
    } catch (_) {
      _snack(source == ImageSource.camera
          ? 'The camera could not be opened. Please allow camera access and try again.'
          : 'The photo could not be opened. Please try another one.');
      return;
    }
    final type = imageMediaType(bytes);
    if (type == null) {
      _snack('Please use a JPG, PNG or WebP photo.');
      return;
    }
    if (bytes.length > 4 * 1024 * 1024) {
      _snack('That photo is too large. Please take a closer, smaller photo.');
      return;
    }
    if (!mounted) return;
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _PhotoNoteDialog(image: bytes),
    );
    if (note == null || !mounted) return;
    final api = context.read<TeacherApi>();
    final speak = context.read<AppState>().speakAnswers;
    final online = context.read<NetStatus>().online;
    await _stopVoice();
    setState(() {
      _turns.add(ChatTurn(true, note.isEmpty ? 'Please help me with this.' : note, image: bytes));
      _thinking = true;
    });
    _scrollDown();
    final reply = online
        ? await api.doubt(widget.chapterRef, bytes, type, note)
        : TeacherReply('', offline: true);
    if (!mounted) return;
    ChatTurn turn;
    if (reply.offline) {
      // Read the photo on the phone and look for a ready answer.
      final text = path == null ? null : await readTextFromPhoto(path);
      if (!mounted) return;
      turn = await _offlineTurn(note.isEmpty ? 'Please help me with this.' : note,
          readFromPhoto: text, photo: bytes, mediaType: type);
    } else {
      turn = ChatTurn(false, reply.text, demo: reply.demo);
    }
    if (!mounted) return;
    setState(() {
      _thinking = false;
      _turns.add(turn);
    });
    _scrollDown();
    if (speak) await _say(turn.text);
  }

  void _snack(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Drops simple Markdown marks so the voice doesn't read them out.
  String _forSpeech(String s) => s.replaceAll(RegExp(r'[*_#`>]+'), '').replaceAll(RegExp(r'\n+'), '. ');

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _toggleMic() async {
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    await _stopVoice();
    if (!_speechReady) {
      _speechReady = await _speech
          .initialize(
        onStatus: (s) {
          if ((s == 'done' || s == 'notListening') && mounted) setState(() => _listening = false);
        },
        onError: (e) {
          if (!mounted) return;
          setState(() => _listening = false);
          if (_onDeviceVoice && e.errorMsg != 'error_no_match' && e.errorMsg != 'error_speech_timeout') {
            _snack('Offline voice needs your phone\'s offline English speech pack. '
                'Turn it on in your phone\'s voice typing settings, or type your question.');
          }
        },
      ).catchError((Object _) => false);
      if (!_speechReady) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Voice input is not available. Please allow the microphone.')));
        }
        return;
      }
    }
    // Offline, the phone recognises speech itself (Android 13+ or with the
    // offline speech pack installed).
    if (!mounted) return;
    _onDeviceVoice = !kIsWeb && !context.read<NetStatus>().online;
    setState(() => _listening = true);
    await _speech.listen(
      onResult: (r) {
        setState(() => _input.text = r.recognizedWords);
        if (r.finalResult && r.recognizedWords.trim().isNotEmpty) {
          setState(() => _listening = false);
          _send(r.recognizedWords);
        }
      },
      onSoundLevelChange: (l) {
        if (mounted) setState(() => _level = ((l + 2) / 12).clamp(0.0, 1.0));
      },
      listenOptions: SpeechListenOptions(
        localeId: 'en_IN',
        partialResults: true,
        listenMode: ListenMode.confirmation,
        pauseFor: const Duration(seconds: 3),
        listenFor: const Duration(seconds: 40),
        onDevice: _onDeviceVoice,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final t = Theme.of(context);
    final status = switch (_mood) {
      AvatarMood.listening => 'Listening…',
      AvatarMood.thinking => 'Thinking…',
      AvatarMood.speaking => 'Speaking',
      AvatarMood.idle => 'Ask me anything from this chapter',
    };
    return Column(
      children: [
        const SizedBox(height: 8),
        GestureDetector(
          onTap: _speaking ? () => _tts.stop() : null,
          child: TeacherAvatar(size: 120, mood: _mood, level: _level),
        ),
        Text(status, style: t.textTheme.labelLarge),
        if (_speaking)
          TextButton.icon(
            onPressed: () => _tts.stop(),
            icon: const Icon(Icons.stop_circle_outlined),
            label: const Text('Stop speaking'),
          ),
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            itemCount: _turns.length + (_thinking ? 1 : 0),
            itemBuilder: (context, i) {
              if (i == _turns.length) {
                return const Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: SizedBox(
                        width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
                );
              }
              final turn = _turns[i];
              final canReport = !turn.fromStudent && !turn.demo && i > 0 && _turns[i - 1].fromStudent;
              return _Bubble(
                turn: turn,
                onSpeak: turn.fromStudent ? null : () => _tts.speak(_forSpeech(turn.text)),
                onAsk: _thinking ? null : _send,
                onReport: canReport ? () => _report(_turns[i - 1].text, turn.text) : null,
              );
            },
          ),
        ),
        if (_turns.length <= 2)
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final s in _suggestions)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(label: Text(s), onPressed: () => _send(s)),
                  ),
              ],
            ),
          ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Ask about a photo',
                  onPressed: _thinking ? null : _photoDoubt,
                  icon: const Icon(Icons.add_a_photo_outlined),
                ),
                IconButton.filledTonal(
                  tooltip: _listening ? 'Stop listening' : 'Speak your question',
                  onPressed: _toggleMic,
                  icon: Icon(_listening ? Icons.stop : Icons.mic),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _input,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                      hintText: 'Type your question',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Send',
                  onPressed: _thinking ? null : () => _send(),
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.turn, this.onSpeak, this.onAsk, this.onReport});
  final ChatTurn turn;
  final VoidCallback? onSpeak;
  final VoidCallback? onReport;
  final void Function(String)? onAsk;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final me = turn.fromStudent;
    return Align(
      alignment: me ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.82),
        decoration: BoxDecoration(
          color: me ? cs.primary : cs.surface,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(me ? 16 : 4),
            bottomRight: Radius.circular(me ? 4 : 16),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (turn.image != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6, right: 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(turn.image!, height: 180, fit: BoxFit.cover),
                ),
              ),
            SelectableText(turn.text, style: TextStyle(color: me ? cs.onPrimary : cs.onSurface)),
            if (me && turn.badge != null)
              Text(turn.badge!, style: TextStyle(fontSize: 11, color: cs.onPrimary.withValues(alpha: 0.8))),
            if (!me && turn.suggestions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8, right: 6),
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final q in turn.suggestions)
                    ActionChip(
                      label: Text(q),
                      visualDensity: VisualDensity.compact,
                      onPressed: onAsk == null ? null : () => onAsk!(q),
                    ),
                ]),
              ),
            if (!me)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (turn.badge != null)
                    Text(turn.badge!, style: TextStyle(fontSize: 11, color: cs.secondary))
                  else if (turn.demo)
                    Text('Demo', style: TextStyle(fontSize: 11, color: cs.secondary)),
                  if (onSpeak != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      tooltip: 'Read aloud',
                      onPressed: onSpeak,
                      icon: const Icon(Icons.volume_up_outlined),
                    ),
                  if (onReport != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      tooltip: 'Report this answer',
                      onPressed: onReport,
                      icon: const Icon(Icons.flag_outlined),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// The kind of picture, from its first bytes, or null if not JPG, PNG or WebP.
String? imageMediaType(Uint8List b) {
  if (b.length > 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return 'image/jpeg';
  if (b.length > 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return 'image/png';
  if (b.length > 12 &&
      String.fromCharCodes(b.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(b.sublist(8, 12)) == 'WEBP') {
    return 'image/webp';
  }
  return null;
}

class _PhotoNoteDialog extends StatefulWidget {
  const _PhotoNoteDialog({required this.image});
  final Uint8List image;

  @override
  State<_PhotoNoteDialog> createState() => _PhotoNoteDialogState();
}

class _PhotoNoteDialogState extends State<_PhotoNoteDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ask about this photo'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(widget.image, height: 200, fit: BoxFit.contain),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLines: 3,
              minLines: 1,
              maxLength: 500,
              decoration: const InputDecoration(
                hintText: 'What do you need help with? (optional)',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(context, _note.text.trim()),
          child: const Text('Send to teacher'),
        ),
      ],
    );
  }
}
