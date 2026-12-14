import 'package:material_ui/material_ui.dart';

import '../models/catalogue.dart';
import '../openstax/cnxml.dart';
import '../openstax/cnxml_view.dart';
import '../openstax/openstax_loader.dart';
import '../layout.dart';

/// Reads one section of an OpenStax chapter inside the app.
class SectionScreen extends StatefulWidget {
  const SectionScreen({super.key, required this.chapterRef, required this.index});
  final ChapterRef chapterRef;
  final int index;

  @override
  State<SectionScreen> createState() => _SectionScreenState();
}

class _SectionScreenState extends State<SectionScreen> {
  late Future<CnxmlPage> _page;

  BookSection get _section => widget.chapterRef.chapter.sections[widget.index];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _page = OpenStaxLoader.page(widget.chapterRef.book, _section.module);
  }

  void _go(int i) {
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => SectionScreen(chapterRef: widget.chapterRef, index: i)));
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.chapterRef;
    final sections = r.chapter.sections;
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.index == 0 ? _section.title : '${r.chapter.no}.${widget.index} ${_section.title}',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(r.book.title, style: t.textTheme.bodySmall),
          ],
        ),
      ),
      body: Readable(child: FutureBuilder<CnxmlPage>(
        future: _page,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                CircularProgressIndicator(),
                SizedBox(height: 12),
                Text('Opening the page…'),
              ]),
            );
          }
          if (snap.hasError || snap.data == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.cloud_off_outlined, size: 48),
                  const SizedBox(height: 12),
                  const Text(
                    'This page could not be loaded. Check the internet connection and try again, '
                    'or download this grade from the home screen to read it offline. '
                    'Once a page opens, it stays on the phone for offline reading.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton(
                      onPressed: () => setState(_load), child: const Text('Try again')),
                ]),
              ),
            );
          }
          final blocks = snap.data!.blocks;
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: blocks.length + 1,
            itemBuilder: (context, i) {
              if (i < blocks.length) return CnxmlBlockView(block: blocks[i]);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      if (widget.index > 0)
                        OutlinedButton.icon(
                          onPressed: () => _go(widget.index - 1),
                          icon: const Icon(Icons.chevron_left),
                          label: const Text('Previous'),
                        ),
                      const Spacer(),
                      if (widget.index < sections.length - 1)
                        FilledButton.icon(
                          onPressed: () => _go(widget.index + 1),
                          icon: const Icon(Icons.chevron_right),
                          label: const Text('Next'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(r.book.credit,
                      style: t.textTheme.bodySmall, textAlign: TextAlign.center),
                ],
              );
            },
          );
        },
      )),
    );
  }
}
