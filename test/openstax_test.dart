import 'dart:io';

import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ncert_learn/openstax/cnxml.dart';
import 'package:ncert_learn/openstax/mathml_tex.dart';
import 'package:xml/xml.dart';

XmlElement _math(String inner) => XmlDocument.parse(
        '<m:math xmlns:m="http://www.w3.org/1998/Math/MathML">$inner</m:math>')
    .rootElement;

void main() {
  test('MathML becomes TeX that the maths renderer accepts', () {
    final cases = {
      '<m:mfrac><m:mn>1</m:mn><m:mn>2</m:mn></m:mfrac>': r'\frac{1}{2}',
      '<m:msup><m:mi>x</m:mi><m:mn>2</m:mn></m:msup>': '{x}^{2}',
      '<m:msqrt><m:mn>9</m:mn></m:msqrt>': r'\sqrt{9}',
      '<m:mi>θ</m:mi>': r'\theta',
      '<m:mrow><m:mn>3</m:mn><m:mo>×</m:mo><m:mn>4</m:mn></m:mrow>': r'3 \times 4',
      '<m:mtext>km/h</m:mtext>': r'\text{km/h}',
    };
    for (final e in cases.entries) {
      final tex = mathmlToTex(_math(e.key));
      expect(tex, e.value);
      expect(Math.tex(tex).parseError, isNull, reason: tex);
    }
  });

  test('an OpenStax page parses, without teacher-only notes', () {
    final src = File('assets/stem/m54108.cnxml').readAsStringSync();
    final page = parseCnxml(src, repo: 'osbooks-physics');
    expect(page.title, 'Relative Motion, Distance, and Displacement');
    expect(page.plainText, contains('displacement'));
    expect(page.plainText, isNot(contains('Teacher Support')));
    expect(page.blocks.whereType<CNote>(), isNotEmpty);
    expect(page.blocks.whereType<CTable>(), isNotEmpty);
    final images = <CImage>[];
    void collect(List<CBlock> bs) {
      for (final b in bs) {
        if (b is CImage) images.add(b);
        if (b is CNote) collect(b.blocks);
      }
    }

    collect(page.blocks);
    expect(images, isNotEmpty);
    expect(images.first.url,
        startsWith('https://raw.githubusercontent.com/openstax/osbooks-physics/main/media/'));
  });

  test('every bundled OpenStax page parses', () {
    for (final f in Directory('assets/stem').listSync().whereType<File>()) {
      if (!f.path.endsWith('.cnxml')) continue;
      final page = parseCnxml(f.readAsStringSync(), repo: 'osbooks-x');
      expect(page.blocks, isNotEmpty, reason: f.path);
    }
  });
}
