import 'dart:convert';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../models/catalogue.dart';
import '../offline/answer_matcher.dart';
import '../offline/net_status.dart';
import '../services/progress_service.dart';
import '../services/app_state.dart';
import '../services/rewards_service.dart';
import '../services/teacher_api.dart';
import 'notes_views.dart';
import 'teacher_avatar.dart';

export 'notes_views.dart' show NotesMode, quickWinQuestions;

/// Short study notes: a one-minute summary, key ideas and a self-check quiz,
/// shown as swipe cards, a mind map that fills in as ideas are learned, or a
/// plain list. The teacher can read them aloud (English or Hindi), and a
/// 3-question quick win at the end earns stars.
/// Hand-written notes ship in assets/data/notes.json; any other chapter's
/// notes are made by the AI teacher from the chapter and kept on the phone.
class NotesTab extends StatefulWidget {
  const NotesTab({super.key, required this.chapterRef});
  final ChapterRef chapterRef;

  @override
  State<NotesTab> createState() => _NotesTabState();
}

class _NotesTabState extends State<NotesTab> with AutomaticKeepAliveClientMixin {
  StudyNotes? _notes;
  bool _loading = false;
  NotesMode _mode = NotesMode.cards;
  final PageController _pager = PageController();
  FlutterTts? _tts;
  bool _listening = false;
  bool _hindi = false;
  int _line = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    context.read<ProgressService>().markRead(widget.chapterRef.chapter.id);
    final id = widget.chapterRef.chapter.id;
    _notes = context.read<Catalogue>().notes[id];
    final cached = context.read<AppState>().cachedNotes(id);
    if (_notes == null && cached != null) {
      _notes = StudyNotes.fromJson(jsonDecode(cached) as Map<String, dynamic>);
    }
    // A test build with no teacher server: show the demo notes straight away
    // instead of asking the student to wait for a server that isn't there.
    if (_notes == null && !AppConfig.backendConfigured) {
      final ready = context.read<Catalogue>().answers[id] ?? const <ReadyAnswer>[];
      _notes = ready.isNotEmpty ? notesFromReadyAnswers(ready) : TeacherApi.demoNotes(widget.chapterRef);
    }
    // Demo notes are tips on how to study, not ideas to swipe through.
    if (_notes?.summary.startsWith('Demo notes') ?? false) _mode = NotesMode.list;
  }

  Future<void> _make() async {
    setState(() => _loading = true);
    final api = context.read<TeacherApi>();
    final state = context.read<AppState>();
    final n = await api.notes(widget.chapterRef);
    if (!n.summary.startsWith('Demo notes')) {
      await state.saveNotes(widget.chapterRef.chapter.id, jsonEncode(n.toJson()));
    }
    if (mounted) {
      setState(() {
        _notes = n;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _listening = false;
    _pager.dispose();
    final tts = _tts;
    if (tts != null) {
      try {
        tts.stop();
      } catch (_) {}
    }
    super.dispose();
  }

  String get _id => widget.chapterRef.chapter.id;

  void _openCard(int page) {
    setState(() => _mode = NotesMode.cards);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pager.hasClients) _pager.jumpToPage(page);
    });
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 6)));
  }

  /// Whether this device has a voice for [lang] (like hi-IN). True when the
  /// device can't tell us, so we still try.
  Future<bool> _hasVoice(FlutterTts tts, String lang) async {
    final short = lang.split('-').first.toLowerCase();
    try {
      final voices = await tts.getVoices;
      if (voices is List && voices.isNotEmpty) {
        return voices.any((v) => v is Map && '${v['locale'] ?? v['language'] ?? ''}'.toLowerCase().startsWith(short));
      }
    } catch (_) {}
    try {
      final ok = await tts.isLanguageAvailable(lang);
      if (ok == false) return false;
    } catch (_) {}
    return true;
  }

  Future<void> _toggleListen() async {
    if (_listening) {
      setState(() => _listening = false);
      try {
        await _tts?.stop();
      } catch (_) {}
      return;
    }
    final n = _notes!;
    final hindi = _hindi && n.hasHindi;
    final texts = hindi ? [n.hiSummary!, ...n.hiIdeas] : [n.summary, ...n.ideas];
    final rewards = context.read<RewardsService>();
    setState(() {
      _listening = true;
      _line = 0;
    });
    _openCard(0);
    final tts = _tts ??= FlutterTts();
    try {
      await tts.awaitSpeakCompletion(true);
      await tts.setSpeechRate(0.45);
      if (hindi) {
        if (!await _hasVoice(tts, 'hi-IN')) {
          setState(() => _listening = false);
          _say('This device has no Hindi voice yet. On a Windows laptop, add one in Settings, Time and '
              'language, Speech, Add voices, Hindi. On an Android phone or tab, add it in Settings, '
              'Text-to-speech. English works now.');
          return;
        }
        await tts.setLanguage('hi-IN');
      } else {
        await tts.setLanguage(await _hasVoice(tts, 'en-IN') ? 'en-IN' : 'en-US');
      }
    } catch (_) {
      // Some devices can't change the voice; the default voice still reads.
    }
    var finished = true;
    for (var i = 0; i < texts.length; i++) {
      if (!_listening || !mounted) {
        finished = false;
        break;
      }
      setState(() => _line = i);
      if (_pager.hasClients) {
        await _pager.animateToPage(i, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
      }
      try {
        await tts.speak(texts[i]);
      } catch (_) {
        finished = false;
        _say('I couldn\'t read aloud on this device. Check that a text-to-speech voice is installed.');
        break;
      }
    }
    if (!mounted) return;
    final wasListening = _listening;
    setState(() => _listening = false);
    if (finished && wasListening) {
      final got = await rewards.listened(_id);
      _say(got > 0 ? 'Well listened! You earned $got stars.' : 'Well listened!');
    }
  }

  Future<void> _quickWin() async {
    final cat = context.read<Catalogue>();
    final qs = quickWinQuestions(
      chapterId: _id,
      bundled: cat.questions[_id] ?? const [],
      ready: cat.answers[_id] ?? const [],
      notes: _notes,
    );
    if (qs.length < 3) {
      _say('A quick win needs a few questions for this chapter. Make practice questions in the Practice tab first.');
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => QuickWinScreen(chapterRef: widget.chapterRef, questions: qs),
    ));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final n = _notes;
    if (n == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.auto_awesome_outlined, size: 48),
            const SizedBox(height: 12),
            Text(
                context.watch<NetStatus>().online
                    ? 'Your teacher can make short notes for this chapter from the book.'
                    : 'You are offline. Your teacher makes notes when you are online, or '
                        'download this class to have them offline.',
                textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _loading ? null : _make,
              icon: _loading
                  ? const SizedBox(
                      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.auto_awesome),
              label: Text(_loading ? 'Making notes…' : 'Make study notes'),
            ),
          ]),
        ),
      );
    }
    final t = Theme.of(context);
    final rewards = context.watch<RewardsService>();
    final learned = rewards.learnedIdeas(_id);
    final hindi = _hindi && n.hasHindi;
    final body = switch (_mode) {
      NotesMode.cards => NoteCards(
          notes: n,
          about: n.summary.startsWith('Demo notes') || n.summary.startsWith(_fromReadyLead),
          chapterId: _id,
          title: widget.chapterRef.chapter.title,
          controller: _pager,
          hindi: hindi,
          learned: learned,
          quickWinBest: rewards.quickWinBest(_id),
          quickWinDone: rewards.quickWinDoneToday(_id),
          onQuickWin: _quickWin,
          onLearn: (i) async {
            final got = await rewards.learnIdea(_id, i, n.ideas.length);
            if (got > 0) _say('+$got star. Idea learned!');
          },
          onPage: (_) => rewards.sawCard(),
        ),
      NotesMode.map => MindMap(
          title: widget.chapterRef.chapter.title,
          notes: n,
          learned: learned,
          onOpen: (i) => _openCard(i + 1),
          onQuickWin: _quickWin,
        ),
      NotesMode.list => _NotesList(notes: n, hindi: hindi, learned: learned),
    };
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            SegmentedButton<NotesMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: NotesMode.cards, icon: Icon(Icons.style_outlined), label: Text('Cards')),
                ButtonSegment(value: NotesMode.map, icon: Icon(Icons.hub_outlined), label: Text('Mind map')),
                ButtonSegment(value: NotesMode.list, icon: Icon(Icons.list), label: Text('List')),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Tooltip(
                message: n.hasHindi ? 'Read the notes in Hindi' : 'Hindi notes for this chapter come from the AI teacher',
                child: FilterChip(
                  label: const Text('हिंदी'),
                  selected: _hindi && n.hasHindi,
                  onSelected: n.hasHindi && !_listening ? (v) => setState(() => _hindi = v) : null,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: _toggleListen,
                icon: Icon(_listening ? Icons.stop_circle_outlined : Icons.headphones),
                label: Text(_listening ? 'Stop' : 'Listen'),
              ),
            ]),
          ],
        ),
      ),
      if (_listening)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(children: [
            const TeacherAvatar(size: 44, mood: AvatarMood.speaking),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _line == 0
                    ? (hindi ? 'आपकी शिक्षिका सारांश पढ़ रही हैं…' : 'Your teacher is reading the summary…')
                    : (hindi
                        ? 'मुख्य बात $_line / ${n.ideas.length}'
                        : 'Key idea $_line of ${n.ideas.length}'),
                style: t.textTheme.bodyMedium,
              ),
            ),
          ]),
        ),
      Expanded(child: body),
    ]);
  }
}

const _fromReadyLead = 'These notes come from the ready answers saved in the app';

/// Notes made on the device from a chapter's ready answers, for a test build
/// with no teacher server. They are shown but never saved.
StudyNotes notesFromReadyAnswers(List<ReadyAnswer> ready) {
  String short(String a) {
    final m = RegExp(r'^(.+?[.!?])(\s|\$)').firstMatch(a.trim());
    final first = m?.group(1) ?? a.trim();
    return first.length > 220 ? '${first.substring(0, 217)}…' : first;
  }

  final ideas = [for (final a in ready.take(8)) '${a.q} ${short(a.a)}'];
  final rest = ready.length > 8 ? ready.skip(8) : ready;
  return StudyNotes(
    summary: '$_fromReadyLead. Fuller notes written by the AI teacher from the chapter come '
        'once the teacher server is set up. The Ask tab has the full answers.',
    ideas: ideas,
    quiz: [for (final a in rest.take(4)) a.q],
  );
}

/// The plain list of the notes, with learned ideas ticked.
class _NotesList extends StatelessWidget {
  const _NotesList({required this.notes, required this.hindi, required this.learned});
  final StudyNotes notes;
  final bool hindi;
  final Set<int> learned;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final n = notes;
    final demo = n.summary.startsWith('Demo notes');
    final fromReady = n.summary.startsWith(_fromReadyLead);
    final ideas = hindi ? n.hiIdeas : n.ideas;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _Section(
            title: demo || fromReady ? 'About these notes' : (hindi ? 'एक मिनट में' : 'In one minute'),
            child: Text(hindi ? n.hiSummary! : n.summary, style: t.textTheme.bodyLarge)),
        _Section(
          title: demo ? 'How to study this chapter' : (hindi ? 'मुख्य बातें' : 'Key ideas'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, idea) in ideas.indexed)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(learned.contains(i) ? Icons.check_circle : Icons.check_circle_outline,
                        size: 18, color: t.colorScheme.primary),
                    const SizedBox(width: 8),
                    Expanded(child: Text(idea)),
                  ]),
                ),
            ],
          ),
        ),
        if (n.quiz.isNotEmpty)
          _Section(
            title: 'Check yourself',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, q) in n.quiz.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text('${i + 1}. $q'),
                  ),
                const SizedBox(height: 4),
                Text('Tip: ask your teacher in the Ask tab to check your answers.',
                    style: t.textTheme.bodySmall),
              ],
            ),
          ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            child,
          ]),
        ),
      );
}
