import 'package:flutter_test/flutter_test.dart';
import 'package:ncert_learn/services/pdf_loader.dart';

void main() {
  test('NCERT PDFs fall back from HTTPS to HTTP', () {
    final s = PdfLoader.sources('https://ncert.nic.in/textbook/pdf/gecu105.pdf');
    expect(s.first.toString(), 'https://ncert.nic.in/textbook/pdf/gecu105.pdf');
    expect(s[1].toString(), 'http://ncert.nic.in/textbook/pdf/gecu105.pdf');
    expect(PdfLoader.fileName('https://ncert.nic.in/textbook/pdf/gecu105.pdf'), 'gecu105.pdf');
  });

  test('only real PDFs are accepted', () {
    expect(PdfLoader.looksLikePdf([0x25, 0x50, 0x44, 0x46, ...List.filled(2000, 0), ...'%%EOF\n'.codeUnits]), isTrue);
    expect(PdfLoader.looksLikePdf([0x25, 0x50, 0x44, 0x46, ...List.filled(2000, 0)]), isFalse,
        reason: 'a download cut short has no end marker');
    expect(PdfLoader.looksLikePdf('<html>blocked</html>'.codeUnits + List.filled(2000, 32)), isFalse);
    expect(PdfLoader.looksLikePdf([0x25, 0x50, 0x44, 0x46]), isFalse);
  });
}
