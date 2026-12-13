import 'stax_image.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:material_ui/material_ui.dart';

import 'cnxml.dart';

/// Draws parsed OpenStax blocks. Links are shown as plain text only.
class CnxmlBlockView extends StatelessWidget {
  const CnxmlBlockView({super.key, required this.block});
  final CBlock block;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final b = block;
    switch (b) {
      case CHeading h:
        final style = h.level <= 2
            ? t.textTheme.titleLarge
            : h.level == 3
                ? t.textTheme.titleMedium
                : t.textTheme.titleSmall;
        return Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 6),
          child: Text(h.text, style: style?.copyWith(fontWeight: FontWeight.w700)),
        );
      case CPara p:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: RichInline(inlines: p.inlines),
        );
      case CList l:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < l.items.length; i++)
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 26,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(l.ordered ? '${i + 1}.' : '•', style: t.textTheme.bodyLarge),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [for (final x in l.items[i]) CnxmlBlockView(block: x)],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      case CImage img:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: staxImage(
                  img.url,
                  fit: BoxFit.contain,
                  loadingBuilder: (c, child, p) => p == null
                      ? child
                      : const SizedBox(height: 120, child: Center(child: CircularProgressIndicator())),
                  errorBuilder: (c, e, s) => Container(
                    padding: const EdgeInsets.all(12),
                    color: t.colorScheme.surfaceContainerHighest,
                    child: Row(children: [
                      const Icon(Icons.image_outlined),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                            img.alt.isEmpty ? 'Picture could not load.' : 'Picture: ${img.alt}',
                            style: t.textTheme.bodySmall),
                      ),
                    ]),
                  ),
                ),
              ),
              if (img.caption.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: RichInline(inlines: img.caption, style: t.textTheme.bodySmall),
                ),
            ],
          ),
        );
      case CMathBlock m:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Math.tex(
              m.tex,
              mathStyle: MathStyle.display,
              textStyle: t.textTheme.bodyLarge,
              onErrorFallback: (_) => Text(m.text, style: t.textTheme.bodyLarge),
            ),
          ),
        );
      case CNote n:
        return Card(
          margin: const EdgeInsets.symmetric(vertical: 10),
          color: t.colorScheme.secondaryContainer.withValues(alpha: 0.45),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (n.title.isNotEmpty)
                  Text(n.title,
                      style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                for (final x in n.blocks) CnxmlBlockView(block: x),
              ],
            ),
          ),
        );
      case CTable tb:
        final cols = tb.rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (tb.caption.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(tb.caption, style: t.textTheme.titleSmall),
                ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Table(
                  defaultColumnWidth: const IntrinsicColumnWidth(),
                  border: TableBorder.all(color: t.dividerColor),
                  children: [
                    for (var r = 0; r < tb.rows.length; r++)
                      TableRow(
                        decoration: r < tb.headerRows
                            ? BoxDecoration(color: t.colorScheme.primaryContainer)
                            : null,
                        children: [
                          for (var c = 0; c < cols; c++)
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 260),
                                child: c < tb.rows[r].length
                                    ? RichInline(
                                        inlines: tb.rows[r][c],
                                        style: r < tb.headerRows
                                            ? t.textTheme.bodyMedium
                                                ?.copyWith(fontWeight: FontWeight.w700)
                                            : t.textTheme.bodyMedium)
                                    : const SizedBox(),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      case CExercise e:
        return Card(
          margin: const EdgeInsets.symmetric(vertical: 8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final x in e.problem) CnxmlBlockView(block: x),
                if (e.solution.isNotEmpty)
                  Theme(
                    data: t.copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('Show the answer'),
                      childrenPadding: const EdgeInsets.only(bottom: 8),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [for (final x in e.solution) CnxmlBlockView(block: x)],
                    ),
                  ),
              ],
            ),
          ),
        );
      case CCode c:
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: t.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(c.text, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
          ),
        );
    }
  }
}

/// A run of text with inline maths, sub/superscripts and small pictures.
class RichInline extends StatelessWidget {
  const RichInline({super.key, required this.inlines, this.style});
  final List<CInline> inlines;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.bodyLarge ?? const TextStyle(fontSize: 16);
    final maxW = MediaQuery.sizeOf(context).width - 56;
    final spans = <InlineSpan>[];
    for (final i in inlines) {
      switch (i) {
        case CText x:
          var s = base;
          if (x.bold) s = s.copyWith(fontWeight: FontWeight.w700);
          if (x.italic) s = s.copyWith(fontStyle: FontStyle.italic);
          if (x.code) s = s.copyWith(fontFamily: 'monospace');
          if (x.sub || x.sup) {
            spans.add(WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: Transform.translate(
                offset: Offset(0, x.sup ? -6 : 4),
                child: Text(x.text, style: s.copyWith(fontSize: (s.fontSize ?? 16) * 0.72)),
              ),
            ));
          } else {
            spans.add(TextSpan(text: x.text, style: s));
          }
        case CMathInline m:
          spans.add(WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxW < 100 ? 100 : maxW),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Math.tex(
                  m.tex,
                  mathStyle: MathStyle.text,
                  textStyle: base,
                  onErrorFallback: (_) => Text(m.text, style: base),
                ),
              ),
            ),
          ));
        case CImageInline img:
          spans.add(WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: staxImage(img.url,
                height: 22, errorBuilder: (c, e, s) => const Icon(Icons.crop_square, size: 18)),
          ));
      }
    }
    return Text.rich(TextSpan(children: spans));
  }
}
