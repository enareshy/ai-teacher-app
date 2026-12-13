import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:pdfx/pdfx.dart';
import 'package:provider/provider.dart';

import '../models/catalogue.dart';
import '../screens/section_screen.dart';
import '../services/pdf_loader.dart';
import '../services/progress_service.dart';

/// Shows the chapter inside the app: NCERT's PDF, or the OpenStax sections
/// for a US STEM chapter.
class ReadTab extends StatefulWidget {
  const ReadTab({super.key, required this.chapterRef});
  final ChapterRef chapterRef;

  @override
  State<ReadTab> createState() => _ReadTabState();
}

class _ReadTabState extends State<ReadTab> with AutomaticKeepAliveClientMixin {
  PdfControllerPinch? _controller;
  String? _error;
  int _page = 1;
  int _pages = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    context.read<ProgressService>().markRead(widget.chapterRef.chapter.id);
    _open();
  }

  Future<void> _open() async {
    if (widget.chapterRef.curriculum == Curriculum.us) return;
    final url = widget.chapterRef.chapter.pdf;
    if (url == null || kIsWeb) return;
    setState(() => _error = null);
    try {
      final Uint8List bytes = await PdfLoader.load(url);
      if (!mounted) return;
      setState(() => _controller = PdfControllerPinch(document: PdfDocument.openData(bytes)));
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not load this chapter\'s pages. Check the internet connection and try again. '
            'To read without the internet, download this class from the download button on the home screen.');
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final r = widget.chapterRef;
    if (r.curriculum == Curriculum.us) return _UsChapter(chapterRef: r);
    if (r.chapter.pdf == null || _error != null || kIsWeb) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_outlined, size: 48),
              const SizedBox(height: 12),
              Text(
                _error ??
                    (kIsWeb && r.chapter.pdf != null
                        ? 'In the Android app this chapter\'s book pages open right here. This web demo can\'t load them, so try Notes and Ask.'
                        : 'This chapter\'s book pages are not in the app yet. Notes and Ask still work.'),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              if (_error != null)
                OutlinedButton(onPressed: _open, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
    if (_controller == null) {
      return const Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(),
          SizedBox(height: 12),
          Text('Opening the chapter from NCERT…'),
        ]),
      );
    }
    return Stack(
      children: [
        PdfViewPinch(
          controller: _controller!,
          onDocumentLoaded: (d) => setState(() => _pages = d.pagesCount),
          onPageChanged: (p) => setState(() => _page = p),
          onDocumentError: (_) => setState(() => _error = 'This PDF could not be shown.'),
        ),
        if (_pages > 0)
          Positioned(
            right: 12,
            bottom: 12,
            child: Chip(label: Text('Page $_page of $_pages')),
          ),
      ],
    );
  }
}

/// A US STEM chapter: its OpenStax sections, or a note for teacher-led topics.
class _UsChapter extends StatelessWidget {
  const _UsChapter({required this.chapterRef});
  final ChapterRef chapterRef;

  @override
  Widget build(BuildContext context) {
    final r = chapterRef;
    final t = Theme.of(context);
    if (r.chapter.sections.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.school_outlined, size: 48, color: t.colorScheme.primary),
              const SizedBox(height: 12),
              const Text(
                'There is no free open textbook for this topic yet, so the AI teacher teaches it. '
                'Open Notes for a short lesson, Practice for questions, or Ask to talk it through.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (var i = 0; i < r.chapter.sections.length; i++)
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: t.colorScheme.primaryContainer,
                child: Text(i == 0 ? '•' : '${r.chapter.no}.$i',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ),
              title: Text(r.chapter.sections[i].title),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => SectionScreen(chapterRef: r, index: i))),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(r.book.credit, style: t.textTheme.bodySmall, textAlign: TextAlign.center),
        ),
      ],
    );
  }
}
