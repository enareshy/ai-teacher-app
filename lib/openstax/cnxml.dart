import 'package:xml/xml.dart';

import 'mathml_tex.dart';

/// A simple, render-ready version of one OpenStax page (a CNXML module).
/// Links are kept as plain text: nothing here opens a browser.

sealed class CInline {
  const CInline();
}

class CText extends CInline {
  const CText(this.text, {this.bold = false, this.italic = false, this.sub = false, this.sup = false, this.code = false});
  final String text;
  final bool bold, italic, sub, sup, code;
  CText withText(String t) => CText(t, bold: bold, italic: italic, sub: sub, sup: sup, code: code);
}

class CMathInline extends CInline {
  const CMathInline(this.tex, this.text);
  final String tex;
  final String text;
}

class CImageInline extends CInline {
  const CImageInline(this.url);
  final String url;
}

sealed class CBlock {
  const CBlock();
}

class CHeading extends CBlock {
  const CHeading(this.text, this.level);
  final String text;
  final int level;
}

class CPara extends CBlock {
  const CPara(this.inlines);
  final List<CInline> inlines;
}

class CList extends CBlock {
  const CList(this.items, {this.ordered = false});
  final List<List<CBlock>> items;
  final bool ordered;
}

class CImage extends CBlock {
  const CImage(this.url, {this.alt = '', this.caption = const []});
  final String url;
  final String alt;
  final List<CInline> caption;
}

class CMathBlock extends CBlock {
  const CMathBlock(this.tex, this.text);
  final String tex;
  final String text;
}

class CNote extends CBlock {
  const CNote(this.title, this.blocks, {this.kind = ''});
  final String title;
  final List<CBlock> blocks;
  final String kind;
}

class CTable extends CBlock {
  const CTable(this.rows, {this.headerRows = 0, this.caption = ''});
  final List<List<List<CInline>>> rows;
  final int headerRows;
  final String caption;
}

class CExercise extends CBlock {
  const CExercise(this.problem, this.solution);
  final List<CBlock> problem;
  final List<CBlock> solution;
}

class CCode extends CBlock {
  const CCode(this.text);
  final String text;
}

class CnxmlPage {
  const CnxmlPage(this.title, this.blocks);
  final String title;
  final List<CBlock> blocks;

  /// All the page's words, for search and for the teacher.
  String get plainText => blocksToText(blocks);
}

/// Parses one CNXML module. [repo] is the OpenStax GitHub repository the
/// module came from, used to build image addresses.
CnxmlPage parseCnxml(String source, {required String repo}) {
  final doc = XmlDocument.parse(source);
  final root = doc.rootElement;
  final title = _child(root, 'title')?.innerText.trim() ?? '';
  final content = _child(root, 'content');
  if (content == null) return CnxmlPage(title, const []);
  final ids = <String, String>{};
  for (final e in content.descendantElements) {
    final id = e.getAttribute('id');
    if (id != null) ids[id] = e.localName;
  }
  final w = _Walker(repo, ids);
  w.walkChildren(content, const _Style(), 2);
  w.flush();
  return CnxmlPage(title, w.out);
}

XmlElement? _child(XmlElement e, String local) {
  for (final c in e.childElements) {
    if (c.localName == local) return c;
  }
  return null;
}

bool _hasClass(XmlElement e, String c) =>
    (e.getAttribute('class') ?? '').split(RegExp(r'\s+')).contains(c);

bool _skipped(XmlElement e) =>
    _hasClass(e, 'os-teacher') ||
    _hasClass(e, 'ost-reading-discard') ||
    _hasClass(e, 'os-embed') ||
    e.localName == 'iframe';

class _Style {
  const _Style({this.bold = false, this.italic = false, this.sub = false, this.sup = false, this.code = false});
  final bool bold, italic, sub, sup, code;
  _Style copy({bool? bold, bool? italic, bool? sub, bool? sup, bool? code}) => _Style(
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      sub: sub ?? this.sub,
      sup: sup ?? this.sup,
      code: code ?? this.code);
}

const _blockTags = {
  'para', 'section', 'list', 'figure', 'subfigure', 'table', 'note', 'exercise', 'example',
  'equation', 'preformat', 'definition', 'glossary', 'quote', 'rule', 'statement', 'proof',
  'problem', 'solution', 'title', 'block', 'div',
};

class _Walker {
  _Walker(this.repo, this.ids);
  final String repo;
  final Map<String, String> ids;
  final List<CBlock> out = [];
  final List<CInline> buf = [];

  _Walker sub() => _Walker(repo, ids);

  List<CBlock> blocksOf(XmlElement e, int level) {
    final w = sub();
    w.walkChildren(e, const _Style(), level);
    w.flush();
    return w.out;
  }

  List<CInline> inlinesOf(XmlElement e) {
    final w = sub();
    w.walkChildren(e, const _Style(), 9);
    final all = <CInline>[...w.buf];
    for (final b in w.out) {
      if (b is CPara) all.addAll(b.inlines);
    }
    return _trim(all);
  }

  void flush() {
    final t = _trim(buf);
    buf.clear();
    if (t.isNotEmpty) out.add(CPara(t));
  }

  String imageUrl(String src) {
    final name = src.split('/').last;
    return 'https://raw.githubusercontent.com/openstax/$repo/main/media/$name';
  }

  String? pickImage(XmlElement media) {
    XmlElement? best;
    for (final img in media.descendantElements.where((x) => x.localName == 'image')) {
      final forWhat = img.getAttribute('for');
      if (forWhat == 'pdf') continue;
      best ??= img;
    }
    final src = best?.getAttribute('src');
    return src == null ? null : imageUrl(src);
  }

  void walkChildren(XmlElement e, _Style st, int level) {
    for (final n in e.children) {
      walk(n, st, level);
    }
  }

  void walk(XmlNode n, _Style st, int level) {
    if (n is XmlText || n is XmlCDATA) {
      final t = n.value!.replaceAll(RegExp(r'\s+'), ' ');
      if (t.isNotEmpty) {
        buf.add(CText(t, bold: st.bold, italic: st.italic, sub: st.sub, sup: st.sup, code: st.code));
      }
      return;
    }
    if (n is! XmlElement) return;
    final e = n;
    if (_skipped(e)) return;
    final tag = e.localName;
    switch (tag) {
      case 'metadata':
      case 'label':
      case 'footnote':
      case 'commentary':
      case 'caption':
      case 'annotation':
        return;
      case 'math':
        final tex = mathmlToTex(e);
        final text = mathmlToText(e);
        if (e.getAttribute('display') == 'block') {
          flush();
          out.add(CMathBlock(tex, text));
        } else {
          buf.add(CMathInline(tex, text));
        }
        return;
      case 'newline':
        buf.add(const CText('\n'));
        return;
      case 'space':
        buf.add(const CText(' '));
        return;
      case 'emphasis':
        final effect = e.getAttribute('effect') ?? 'bold';
        walkChildren(
            e,
            effect == 'italics'
                ? st.copy(italic: true)
                : effect == 'bold'
                    ? st.copy(bold: true)
                    : st,
            level);
        return;
      case 'term':
        walkChildren(e, st.copy(bold: true), level);
        return;
      case 'sub':
        walkChildren(e, st.copy(sub: true), level);
        return;
      case 'sup':
        walkChildren(e, st.copy(sup: true), level);
        return;
      case 'foreign':
      case 'cite-title':
        walkChildren(e, st.copy(italic: true), level);
        return;
      case 'link':
        if (e.children.isEmpty || e.innerText.trim().isEmpty) {
          final target = e.getAttribute('target-id');
          if (target == null) return;
          final kind = switch (ids[target]) {
            'figure' || 'subfigure' || 'media' => 'the figure',
            'table' => 'the table',
            'example' => 'the example',
            'equation' => 'the equation',
            'exercise' => 'the exercise',
            'section' => 'the section',
            _ => 'the book',
          };
          buf.add(CText(kind, bold: st.bold, italic: st.italic));
          return;
        }
        walkChildren(e, st, level);
        return;
      case 'code':
        if (e.getAttribute('display') == 'block' || e.parentElement?.localName == 'content') {
          flush();
          out.add(CCode(e.innerText.trimRight()));
        } else {
          walkChildren(e, st.copy(code: true), level);
        }
        return;
      case 'preformat':
        flush();
        out.add(CCode(e.innerText.trimRight()));
        return;
      case 'media':
        final url = pickImage(e);
        if (url == null) return;
        if (e.getAttribute('display') == 'inline' && e.parentElement?.localName != 'figure') {
          buf.add(CImageInline(url));
        } else {
          flush();
          out.add(CImage(url, alt: e.getAttribute('alt') ?? ''));
        }
        return;
    }
    if (!_blockTags.contains(tag)) {
      // span, cite, quote inline, q, and anything unknown: keep the words.
      walkChildren(e, st, level);
      return;
    }
    flush();
    switch (tag) {
      case 'para':
      case 'block':
      case 'div':
      case 'statement':
      case 'rule':
      case 'proof':
      case 'quote':
      case 'problem':
        walkChildren(e, st, level);
        flush();
      case 'title':
        final t = e.innerText.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (t.isNotEmpty) out.add(CHeading(t, level));
      case 'section':
        walkChildren(e, st, level + 1);
        flush();
      case 'list':
        final items = [
          for (final it in e.childElements.where((x) => x.localName == 'item')) blocksOf(it, level + 1)
        ];
        final ordered = e.getAttribute('list-type') == 'enumerated' ||
            e.getAttribute('number-style') != null;
        if (items.isNotEmpty) out.add(CList(items, ordered: ordered));
      case 'figure':
      case 'subfigure':
        final caption = _child(e, 'caption');
        final capInl = caption == null ? <CInline>[] : inlinesOf(caption);
        final medias = e.descendantElements.where((x) => x.localName == 'media').toList();
        for (var i = 0; i < medias.length; i++) {
          final url = pickImage(medias[i]);
          if (url == null) continue;
          out.add(CImage(url,
              alt: medias[i].getAttribute('alt') ?? '',
              caption: i == medias.length - 1 ? capInl : const []));
        }
      case 'table':
        final rows = <List<List<CInline>>>[];
        var header = 0;
        for (final part in e.descendantElements.where((x) => x.localName == 'thead' || x.localName == 'tbody')) {
          for (final row in part.childElements.where((x) => x.localName == 'row')) {
            rows.add([
              for (final entry in row.childElements.where((x) => x.localName == 'entry')) inlinesOf(entry)
            ]);
            if (part.localName == 'thead') header++;
          }
        }
        final tTitle = _child(e, 'title')?.innerText.trim() ?? '';
        if (rows.isNotEmpty) out.add(CTable(rows, headerRows: header, caption: tTitle));
      case 'note':
      case 'example':
      case 'glossary':
        final title = _child(e, 'title')?.innerText.replaceAll(RegExp(r'\s+'), ' ').trim() ??
            (tag == 'example' ? 'Example' : '');
        final inner = sub();
        for (final c in e.children) {
          if (c is XmlElement && c.localName == 'title') continue;
          inner.walk(c, const _Style(), level + 1);
        }
        inner.flush();
        if (inner.out.isNotEmpty) {
          out.add(CNote(title, inner.out, kind: e.getAttribute('class') ?? tag));
        }
      case 'exercise':
        final problem = <CBlock>[];
        final solution = <CBlock>[];
        for (final c in e.childElements) {
          if (_skipped(c)) continue;
          if (c.localName == 'problem') problem.addAll(blocksOf(c, level + 1));
          if (c.localName == 'solution') solution.addAll(blocksOf(c, level + 1));
        }
        if (problem.isNotEmpty) out.add(CExercise(problem, solution));
      case 'solution':
        walkChildren(e, st, level);
        flush();
      case 'equation':
        final maths = e.childElements.where((x) => x.localName == 'math').toList();
        if (maths.length == 1 && e.childElements.length <= 2) {
          out.add(CMathBlock(mathmlToTex(maths.first), mathmlToText(maths.first)));
        } else {
          walkChildren(e, st, level);
          flush();
        }
      case 'definition':
        final term = _child(e, 'term');
        final inl = <CInline>[];
        if (term != null) inl.add(CText('${term.innerText.trim()}: ', bold: true));
        for (final m in e.childElements.where((x) => x.localName == 'meaning')) {
          inl.addAll(inlinesOf(m));
          inl.add(const CText(' '));
        }
        final t = _trim(inl);
        if (t.isNotEmpty) out.add(CPara(t));
    }
  }
}

List<CInline> _trim(List<CInline> list) {
  final l = List<CInline>.of(list);
  bool blank(CInline i) => i is CText && i.text.trim().isEmpty;
  while (l.isNotEmpty && blank(l.first)) {
    l.removeAt(0);
  }
  while (l.isNotEmpty && blank(l.last)) {
    l.removeLast();
  }
  if (l.isEmpty) return l;
  if (l.first is CText) {
    final f = l.first as CText;
    l[0] = f.withText(f.text.trimLeft());
  }
  if (l.last is CText) {
    final f = l.last as CText;
    l[l.length - 1] = f.withText(f.text.trimRight());
  }
  return l;
}

String inlinesToText(List<CInline> l) => l
    .map((i) => switch (i) {
          CText t => t.text,
          CMathInline m => m.text,
          CImageInline _ => '',
        })
    .join();

String blocksToText(List<CBlock> blocks) {
  final b = StringBuffer();
  for (final x in blocks) {
    switch (x) {
      case CHeading h:
        b.writeln('\n${h.text}');
      case CPara p:
        b.writeln(inlinesToText(p.inlines));
      case CList l:
        for (final it in l.items) {
          b.writeln('- ${blocksToText(it).trim()}');
        }
      case CImage i:
        if (i.caption.isNotEmpty) b.writeln('[Figure: ${inlinesToText(i.caption)}]');
      case CMathBlock m:
        b.writeln(m.text);
      case CNote n:
        b.writeln('\n${n.title}');
        b.write(blocksToText(n.blocks));
      case CTable t:
        for (final r in t.rows) {
          b.writeln(r.map(inlinesToText).join(' | '));
        }
      case CExercise e:
        b.write(blocksToText(e.problem));
      case CCode c:
        b.writeln(c.text);
    }
  }
  return b.toString();
}
