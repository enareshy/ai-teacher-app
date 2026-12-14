import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/catalogue.dart';
import '../offline/net_status.dart';
import '../offline/pack_service.dart';
import '../services/app_state.dart';
import '../layout.dart';

String formatBytes(int b) {
  if (b < 1000) return '$b B';
  if (b < 1000 * 1000) return '${(b / 1000).toStringAsFixed(0)} KB';
  if (b < 1000 * 1000 * 1000) return '${(b / 1e6).toStringAsFixed(b < 10e6 ? 1 : 0)} MB';
  return '${(b / 1e9).toStringAsFixed(1)} GB';
}

/// Download packs: choose a class and subject, see the size, download, and
/// manage or delete what is on the phone.
class PacksScreen extends StatefulWidget {
  const PacksScreen({super.key});

  @override
  State<PacksScreen> createState() => _PacksScreenState();
}

class _PacksScreenState extends State<PacksScreen> {
  late Curriculum _cur;
  int? _classNo;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    _cur = s.curriculum;
    _classNo = s.classNo;
  }

  @override
  Widget build(BuildContext context) {
    final packs = context.watch<PackService>();
    final cat = context.read<Catalogue>();
    final t = Theme.of(context);
    final classes = cat.classesFor(_cur);
    final plans = _classNo == null ? const <PackPlan>[] : packs.plansFor(_cur, _classNo!);
    return Scaffold(
      appBar: AppBar(title: const Text('Download for offline')),
      body: Readable(child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Download a class or a subject to study without the internet: the book pages, '
            'notes, practice questions and ready-made answers from your teacher. '
            'Videos stay online, because YouTube does not allow saving them.',
            style: t.textTheme.bodyMedium,
          ),
          if (!packs.canDownload) ...[
            const SizedBox(height: 12),
            Card(
              color: t.colorScheme.tertiaryContainer,
              child: const ListTile(
                leading: Icon(Icons.phone_android),
                title: Text('Downloads work in the Android app'),
                subtitle: Text('This web version always needs the internet. You can still see the sizes here.'),
              ),
            ),
          ],
          if (packs.installed.isNotEmpty) ...[
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: Text('On this phone', style: t.textTheme.titleMedium)),
              Text(formatBytes(packs.totalBytes), style: t.textTheme.labelLarge),
            ]),
            const SizedBox(height: 4),
            for (final p in packs.installed) _InstalledTile(pack: p),
          ],
          const SizedBox(height: 20),
          Text('Choose what to download', style: t.textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<Curriculum>(
            segments: const [
              ButtonSegment(value: Curriculum.ncert, label: Text('India (NCERT)')),
              ButtonSegment(value: Curriculum.us, label: Text('US STEM')),
            ],
            selected: {_cur},
            onSelectionChanged: (v) => setState(() {
              _cur = v.first;
              _classNo = null;
            }),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: classes.any((c) => c.number == _classNo) ? _classNo : null,
            decoration: InputDecoration(labelText: _cur == Curriculum.us ? 'Grade' : 'Class'),
            items: [
              for (final c in classes) DropdownMenuItem(value: c.number, child: Text(c.label)),
            ],
            onChanged: (v) => setState(() => _classNo = v),
          ),
          const SizedBox(height: 8),
          for (final p in plans) _PlanTile(plan: p),
        ],
      )),
    );
  }
}

class _PlanTile extends StatelessWidget {
  const _PlanTile({required this.plan});
  final PackPlan plan;

  @override
  Widget build(BuildContext context) {
    final packs = context.watch<PackService>();
    final have = packs.installedFor(plan.id);
    final busy = packs.active?.id == plan.id;
    final prog = packs.progress;
    final t = Theme.of(context);
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: Icon(plan.subject == null ? Icons.library_books_outlined : Icons.menu_book_outlined),
            title: Text(plan.subject ?? 'Whole ${plan.curriculum.levelWord.toLowerCase()}'),
            subtitle: Text(have == null
                ? '${plan.chapters.length} chapters'
                : have.complete
                    ? 'Downloaded · ${formatBytes(have.bytes)}'
                    : 'Part downloaded · ${have.failed.length} chapters still to get'),
            trailing: busy
                ? TextButton(onPressed: packs.cancel, child: const Text('Stop'))
                : have != null && have.complete
                    ? const Icon(Icons.download_done)
                    : FilledButton.tonal(
                        onPressed: packs.active != null ? null : () => showDownloadSheet(context, plan),
                        child: Text(have == null ? 'Download' : 'Finish'),
                      ),
          ),
          if (busy && prog != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                LinearProgressIndicator(value: prog.total == 0 ? null : prog.done / prog.total),
                const SizedBox(height: 4),
                Text('${prog.done + 1} of ${prog.total}: ${prog.current}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: t.textTheme.bodySmall),
              ]),
            ),
        ],
      ),
    );
  }
}

/// Shows the size first; the download starts only when the student agrees.
Future<void> showDownloadSheet(BuildContext context, PackPlan plan) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _DownloadSheet(plan: plan),
  );
}

class _DownloadSheet extends StatefulWidget {
  const _DownloadSheet({required this.plan});
  final PackPlan plan;

  @override
  State<_DownloadSheet> createState() => _DownloadSheetState();
}

class _DownloadSheetState extends State<_DownloadSheet> {
  PackSize? _size;
  bool _pictures = true;

  @override
  void initState() {
    super.initState();
    context.read<PackService>().measure(widget.plan).then((s) {
      if (mounted) setState(() => _size = s);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final packs = context.read<PackService>();
    final net = context.watch<NetStatus>();
    final s = _size;
    final total = s?.total(withPictures: _pictures);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.plan.title, style: t.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text('${widget.plan.chapters.length} chapters', style: t.textTheme.bodyMedium),
            const SizedBox(height: 16),
            if (s == null)
              const Row(children: [
                SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: 12),
                Text('Checking the size…'),
              ])
            else ...[
              Text('${s.exact ? '' : 'About '}${formatBytes(total!)}',
                  style: t.textTheme.headlineMedium),
              const SizedBox(height: 8),
              _row('Book pages', s.book),
              if (s.pictures > 0) _row('Pictures in the book (estimate)', _pictures ? s.pictures : 0),
              _row('Notes, practice and ready answers (estimate)', s.teacher),
              if (widget.plan.hasPictures)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Include pictures'),
                  subtitle: const Text('Turn off to save space; the text still works.'),
                  value: _pictures,
                  onChanged: (v) => setState(() => _pictures = v),
                ),
              if (net.onMobileData)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('You are on mobile data. Wi-Fi may cost less for a big download.',
                      style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.error)),
                ),
              if (!net.online)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('You are offline. Connect to the internet to download.',
                      style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.error)),
                ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.download),
              label: Text(s == null ? 'Download' : 'Download ${formatBytes(total!)}'),
              onPressed: s == null || !packs.canDownload || !net.online
                  ? null
                  : () {
                      Navigator.pop(context);
                      final messenger = ScaffoldMessenger.of(context);
                      packs.download(widget.plan, pictures: _pictures).then((p) {
                        if (p == null) return;
                        messenger.showSnackBar(SnackBar(
                            content: Text(p.complete
                                ? '${p.title} is ready to use offline.'
                                : '${p.title}: ${p.failed.length} chapters could not download. Tap Finish to try again.')));
                      });
                    },
            ),
            if (!packs.canDownload)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Downloads work in the Android app.',
                    textAlign: TextAlign.center, style: t.textTheme.bodySmall),
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, int bytes) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [Expanded(child: Text(label)), Text(formatBytes(bytes))]),
      );
}

class _InstalledTile extends StatelessWidget {
  const _InstalledTile({required this.pack});
  final InstalledPack pack;

  @override
  Widget build(BuildContext context) {
    final packs = context.read<PackService>();
    final date = DateTime.fromMillisecondsSinceEpoch(pack.at);
    final notes = [
      formatBytes(pack.bytes),
      '${pack.chapterIds.length} chapters',
      if (!pack.pictures) 'no pictures',
      if (!pack.complete) '${pack.failed.length} not downloaded',
      if (pack.teacherMissing > 0) '${pack.teacherMissing} without ready answers',
      if (pack.mock) 'sample answers only',
    ];
    return Card(
      child: ListTile(
        leading: Icon(pack.complete ? Icons.download_done : Icons.downloading),
        title: Text(pack.title),
        subtitle: Text('${notes.join(' · ')}\nSaved ${date.day}/${date.month}/${date.year}'),
        isThreeLine: true,
        trailing: IconButton(
          tooltip: 'Delete',
          icon: const Icon(Icons.delete_outline),
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text('Delete ${pack.title}?'),
                content: Text('This frees about ${formatBytes(pack.bytes)}. '
                    'Your progress stays. You can download it again later.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
                ],
              ),
            );
            if (ok == true) await packs.delete(pack);
          },
        ),
      ),
    );
  }
}
