import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/catalogue.dart';
import '../offline/net_status.dart';
import '../offline/pack_service.dart';
import '../offline/sync_service.dart';
import '../screens/chapter_screen.dart';
import '../screens/packs_screen.dart';
import '../layout.dart';

/// Home card: says when the phone is offline, how many questions are waiting
/// to be sent, and when the teacher's answers to them have come back.
class OfflineCard extends StatelessWidget {
  const OfflineCard({super.key});

  @override
  Widget build(BuildContext context) {
    final net = context.watch<NetStatus>();
    final sync = context.watch<SyncService>();
    final packs = context.watch<PackService>();
    final t = Theme.of(context);
    final unseen = sync.unseenAnswers;
    final waiting = sync.pending.length;
    final children = <Widget>[];
    if (unseen.isNotEmpty) {
      children.add(Card(
        color: t.colorScheme.primaryContainer,
        child: ListTile(
          leading: const Icon(Icons.mark_chat_unread_outlined),
          title: Text(unseen.length == 1
              ? 'Your teacher answered your saved question'
              : 'Your teacher answered ${unseen.length} saved questions'),
          subtitle: Text(unseen.first.question, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => const SavedQuestionsScreen())),
        ),
      ));
    }
    if (!net.online) {
      children.add(Card(
        color: t.colorScheme.surfaceContainerHighest,
        child: ListTile(
          leading: const Icon(Icons.cloud_off_outlined),
          title: const Text('You are offline'),
          subtitle: Text(packs.installed.isEmpty
              ? 'Practice, notes and sample answers still work. Download a class when you are online to read it offline.'
              : 'Your downloads, practice, ready answers and voice still work.'
                  '${waiting > 0 ? ' $waiting saved ${waiting == 1 ? 'question goes' : 'questions go'} to your teacher when you are back online.' : ''}'),
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => const PacksScreen())),
        ),
      ));
    } else if (waiting > 0) {
      children.add(Card(
        child: ListTile(
          leading: sync.syncing
              ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.outbox_outlined),
          title: Text('$waiting saved ${waiting == 1 ? 'question' : 'questions'} waiting to send'),
          subtitle: const Text('They go to your teacher as soon as the server can be reached.'),
          trailing: TextButton(onPressed: sync.syncing ? null : sync.syncNow, child: const Text('Send now')),
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => const SavedQuestionsScreen())),
        ),
      ));
    }
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(children: children),
    );
  }
}

/// Questions asked while offline, and the teacher's answers once they came.
class SavedQuestionsScreen extends StatefulWidget {
  const SavedQuestionsScreen({super.key});

  @override
  State<SavedQuestionsScreen> createState() => _SavedQuestionsScreenState();
}

class _SavedQuestionsScreenState extends State<SavedQuestionsScreen> {
  late final List<QueuedDoubt> _fresh;

  @override
  void initState() {
    super.initState();
    final sync = context.read<SyncService>();
    _fresh = sync.unseenAnswers;
    WidgetsBinding.instance.addPostFrameCallback((_) => sync.markSeen(_fresh));
  }

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncService>();
    final cat = context.read<Catalogue>();
    final t = Theme.of(context);
    final all = <QueuedDoubt>{...sync.pending.reversed, ...sync.unseenAnswers, ..._fresh}.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Saved questions')),
      body: Readable(child: all.isEmpty
          ? const Center(child: Text('No saved questions.'))
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final d in all)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(d.chapterTitle, style: t.textTheme.labelMedium),
                        const SizedBox(height: 4),
                        Row(children: [
                          if (d.hasPhoto) const Padding(
                              padding: EdgeInsets.only(right: 6), child: Icon(Icons.photo_outlined, size: 18)),
                          Expanded(child: Text(d.question, style: t.textTheme.titleSmall)),
                        ]),
                        const SizedBox(height: 8),
                        if (d.answered)
                          SelectableText(d.answer!)
                        else
                          Text('Waiting to send to your teacher.',
                              style: t.textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
                        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                          if (!d.answered)
                            TextButton(onPressed: () => sync.remove(d), child: const Text('Remove')),
                          if (cat.chapterById(d.chapterId) case final r?)
                            TextButton(
                              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                                  builder: (_) => ChapterScreen(chapterRef: r))),
                              child: const Text('Open chapter'),
                            ),
                        ]),
                      ]),
                    ),
                  ),
              ],
            )),
    );
  }
}
