import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../models/catalogue.dart';
import '../offline/answer_matcher.dart';
import '../offline/net_status.dart';
import '../services/progress_service.dart';
import '../services/app_state.dart';
import '../services/teacher_api.dart';

/// Short study notes: a one-minute summary, key ideas and a self-check quiz.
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
  Widget build(BuildContext context) {
    super.build(context);
    final t = Theme.of(context);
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
    final demo = n.summary.startsWith('Demo notes');
    final fromReady = n.summary.startsWith(_fromReadyLead);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _Section(
            title: demo || fromReady ? 'About these notes' : 'In one minute',
            child: Text(n.summary, style: t.textTheme.bodyLarge)),
        _Section(
          title: demo ? 'How to study this chapter' : 'Key ideas',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final i in n.ideas)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.check_circle_outline, size: 18, color: t.colorScheme.primary),
                    const SizedBox(width: 8),
                    Expanded(child: Text(i)),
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
