import 'package:xml/xml.dart';

/// Turns MathML (as used in OpenStax books) into TeX for flutter_math_fork.
/// Covers the common elements; anything unusual falls back to plain text.
String mathmlToTex(XmlElement math) => _conv(math).replaceAll(RegExp(r'\s+'), ' ').trim();

const _sym = <String, String>{
  '−': '-', '×': r'\times ', '÷': r'\div ', '±': r'\pm ', '∓': r'\mp ', '≤': r'\le ', '≥': r'\ge ',
  '≠': r'\ne ', '≈': r'\approx ', '·': r'\cdot ', '⋅': r'\cdot ', '∙': r'\cdot ', '∞': r'\infty ',
  '→': r'\to ', '←': r'\leftarrow ', '⇒': r'\Rightarrow ', '⇔': r'\Leftrightarrow ', '↔': r'\leftrightarrow ',
  '°': r'^{\circ}', '∑': r'\sum ', '∏': r'\prod ', '∫': r'\int ', '∮': r'\oint ', '√': r'\surd ',
  '∂': r'\partial ', '∇': r'\nabla ', '∈': r'\in ', '∉': r'\notin ', '⊂': r'\subset ', '⊆': r'\subseteq ',
  '∪': r'\cup ', '∩': r'\cap ', '∅': r'\emptyset ', '∠': r'\angle ', '⊥': r'\perp ', '∥': r'\parallel ',
  '△': r'\triangle ', '≅': r'\cong ', '∼': r'\sim ', '~': r'\sim ', '≡': r'\equiv ', '∝': r'\propto ',
  '…': r'\ldots ', '⋯': r'\cdots ', '′': "'", '″': "''", '|': r'\vert ', '‖': r'\Vert ',
  '⟨': r'\langle ', '⟩': r'\rangle ', '⌊': r'\lfloor ', '⌋': r'\rfloor ', '⌈': r'\lceil ', '⌉': r'\rceil ',
  '{': r'\{', '}': r'\}', '%': r'\%', r'$': r'\$', '#': r'\#', '&': r'\&', '_': r'\_', '\\': r'\backslash ',
  '^': r'\hat{}', '⁡': '', '⁢': '', '⁣': '', ' ': r'\ ', ' ': r'\,', '​': '',
  'α': r'\alpha ', 'β': r'\beta ', 'γ': r'\gamma ', 'δ': r'\delta ', 'ε': r'\varepsilon ', 'ϵ': r'\epsilon ',
  'ζ': r'\zeta ', 'η': r'\eta ', 'θ': r'\theta ', 'ι': r'\iota ', 'κ': r'\kappa ', 'λ': r'\lambda ',
  'μ': r'\mu ', 'µ': r'\mu ', 'ν': r'\nu ', 'ξ': r'\xi ', 'π': r'\pi ', 'ρ': r'\rho ', 'σ': r'\sigma ',
  'τ': r'\tau ', 'υ': r'\upsilon ', 'φ': r'\phi ', 'ϕ': r'\phi ', 'χ': r'\chi ', 'ψ': r'\psi ', 'ω': r'\omega ',
  'Γ': r'\Gamma ', 'Δ': r'\Delta ', '∆': r'\Delta ', 'Θ': r'\Theta ', 'Λ': r'\Lambda ', 'Ξ': r'\Xi ',
  'Π': r'\Pi ', 'Σ': r'\Sigma ', 'Φ': r'\Phi ', 'Ψ': r'\Psi ', 'Ω': r'\Omega ',
};

const _functions = {'sin', 'cos', 'tan', 'cot', 'sec', 'csc', 'log', 'ln', 'exp', 'lim', 'max', 'min', 'det', 'arcsin', 'arccos', 'arctan', 'sinh', 'cosh', 'tanh'};

String _chars(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    b.write(_sym[c] ?? c);
  }
  return b.toString();
}

String _textEscape(String s) => s
    .replaceAll('\\', '')
    .replaceAll('ℳ', 'M')
    .replaceAll('·', '.')
    .replaceAll('≠', '=/=')
    .replaceAll('\u0338', '')
    .replaceAll('{', r'\{')
    .replaceAll('}', r'\}')
    .replaceAll('%', r'\%')
    .replaceAll(r'$', r'\$')
    .replaceAll('#', r'\#')
    .replaceAll('&', r'\&')
    .replaceAll('_', r'\_');

String _kids(XmlElement e) => e.childElements.map(_conv).join(' ');

String _arg(XmlElement e, int i) {
  final list = e.childElements.toList();
  return i < list.length ? '{${_conv(list[i])}}' : '{}';
}

String _conv(XmlElement e) {
  final text = e.innerText.trim();
  switch (e.localName) {
    case 'mi':
      if (_functions.contains(text)) return '\\$text ';
      if (text.length > 1 && RegExp(r'^[A-Za-z]+$').hasMatch(text)) return '\\mathrm{$text}';
      return _chars(text);
    case 'mn':
      return _chars(text);
    case 'mo':
      if (text == '(' || text == ')' || text == '[' || text == ']') return text;
      return _chars(text);
    case 'mtext':
    case 'ms':
      return text.isEmpty ? '' : '\\text{${_textEscape(text)}}';
    case 'mspace':
      return '~';
    case 'msup':
      return '{${_conv(e.childElements.first)}}^${_arg(e, 1)}';
    case 'msub':
      return '{${_conv(e.childElements.first)}}_${_arg(e, 1)}';
    case 'msubsup':
      return '{${_conv(e.childElements.first)}}_${_arg(e, 1)}^${_arg(e, 2)}';
    case 'mfrac':
      return '\\frac${_arg(e, 0)}${_arg(e, 1)}';
    case 'msqrt':
      return '\\sqrt{${_kids(e)}}';
    case 'mroot':
      return '\\sqrt[${_conv(e.childElements.elementAt(1))}]${_arg(e, 0)}';
    case 'mover':
      final over = e.childElements.length > 1 ? e.childElements.elementAt(1).innerText.trim() : '';
      if (over == '¯' || over == '‾' || over == '―' || over == '_') return '\\overline${_arg(e, 0)}';
      if (over == '→' || over == '⇀') return '\\vec${_arg(e, 0)}';
      if (over == '^') return '\\hat${_arg(e, 0)}';
      return '\\overset${_arg(e, 1)}${_arg(e, 0)}';
    case 'munder':
      return '\\underset${_arg(e, 1)}${_arg(e, 0)}';
    case 'munderover':
      return '{${_conv(e.childElements.first)}}_${_arg(e, 1)}^${_arg(e, 2)}';
    case 'mtable':
      final rows = [
        for (final tr in e.childElements)
          [for (final td in tr.childElements) _kids(td)].join(' & ')
      ];
      final cols = e.childElements.isEmpty ? 1 : e.childElements.first.childElements.length;
      return '\\begin{array}{${'l' * (cols < 1 ? 1 : cols)}}${rows.join(r' \\ ')}\\end{array}';
    case 'mfenced':
      final open = e.getAttribute('open') ?? '(';
      final close = e.getAttribute('close') ?? ')';
      String d(String s) => s.isEmpty ? '.' : (s == '{' ? r'\{' : s == '}' ? r'\}' : s);
      return '\\left${d(open)}${e.childElements.map(_conv).join(',')}\\right${d(close)}';
    case 'menclose':
      return e.getAttribute('notation') == 'box' ? '\\boxed{${_kids(e)}}' : _kids(e);
    case 'semantics':
      return e.childElements.isEmpty ? '' : _conv(e.childElements.first);
    case 'annotation':
    case 'annotation-xml':
    case 'mphantom':
    case 'none':
    case 'mprescripts':
      return '';
    default:
      return _kids(e);
  }
}

/// Plain-text version of the formula, used when TeX can't be drawn.
String mathmlToText(XmlElement math) => math.innerText.replaceAll(RegExp(r'\s+'), ' ').trim();
