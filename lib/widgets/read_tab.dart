import 'dart:typed_data';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:pdfx/pdfx.dart';
import 'package:provider/provider.dart';

import '../models/catalogue.dart';
import '../screens/section_screen.dart';
import '../screens/windows_web_screen.dart';
import '../offline/offline_paths.dart';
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

/// The pinch-zoom reader doesn't work on Windows, so Windows uses the
/// page-by-page reader with Previous and Next.
bool get _onWindows => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

class _ReadTabState extends State<ReadTab> with AutomaticKeepAliveClientMixin {
  PdfControllerPinch? _controller;
  PdfController? _pages1;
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
      setState(() {
        if (_onWindows) {
          // On Windows pdfx reads a document from memory unreliably (it can
          // fail with "Document failed to open"), so open the copy that
          // PdfLoader saved on disk, and use memory only if there is none.
          final saved = OfflinePaths.existing(OfflinePaths.pdf(url));
          _pages1 = PdfController(
              document: saved != null ? PdfDocument.openFile(saved.path) : PdfDocument.openData(bytes));
        } else {
          _controller = PdfControllerPinch(document: PdfDocument.openData(bytes));
        }
      });
    } catch (e) {
      debugPrint('Read tab: could not load $url: $e');
      if (mounted) {
        setState(() => _error = 'Could not load this chapter\'s pages from NCERT. Check the internet connection and try again. '
            'To read without the internet, download this class from the download button on the home screen.');
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _pages1?.dispose();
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
                Wrap(spacing: 12, runSpacing: 8, alignment: WrapAlignment.center, children: [
                  OutlinedButton(onPressed: _open, child: const Text('Try again')),
                  if (_onWindows)
                    FilledButton.tonal(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => WindowsWebScreen(url: r.chapter.pdf!, title: r.chapter.title))),
                      child: const Text('Open on NCERT\'s site'),
                    ),
                ]),
            ],
          ),
        ),
      );
    }
    if (_pages1 != null) return _windowsReader(_pages1!);
    if (_controller == null) {
      final r = widget.chapterRef;
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 12),
          const Text('Opening the chapter from NCERT…'),
          if (_onWindows && r.chapter.pdf != null) ...[
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => WindowsWebScreen(url: r.chapter.pdf!, title: r.chapter.title))),
              child: const Text('Taking long? Open on NCERT\'s site'),
            ),
          ],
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

  /// Page-by-page reader for Windows: mouse wheel, arrow keys or the buttons.
  Widget _windowsReader(PdfController c) {
    void go(int delta) {
      final p = _page + delta;
      if (p >= 1 && p <= _pages) c.animateToPage(p, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => go(1),
        const SingleActivator(LogicalKeyboardKey.pageDown): () => go(1),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => go(-1),
        const SingleActivator(LogicalKeyboardKey.pageUp): () => go(-1),
      },
      child: Focus(
        autofocus: true,
        child: Column(children: [
          Expanded(
            child: PdfView(
              controller: c,
              scrollDirection: Axis.vertical,
              onDocumentLoaded: (d) => setState(() => _pages = d.pagesCount),
              onPageChanged: (p) => setState(() => _page = p),
              onDocumentError: (e) {
                debugPrint('Read tab: PDF could not be shown: $e');
                setState(() {
                  _pages1 = null;
                  _error = 'This chapter\'s pages could not be shown in the app.';
                });
              },
            ),
          ),
          Material(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton(
                    tooltip: 'Previous page', onPressed: _page > 1 ? () => go(-1) : null, icon: const Icon(Icons.chevron_left)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(_pages > 0 ? 'Page $_page of $_pages' : 'Opening…'),
                ),
                IconButton(
                    tooltip: 'Next page', onPressed: _page < _pages ? () => go(1) : null, icon: const Icon(Icons.chevron_right)),
              ]),
            ),
          ),
        ]),
      ),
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
