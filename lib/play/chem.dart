/// Small helpers for chemical formulas: counting atoms and showing
/// subscripts, used by the equation scenes and the balancing game.
class Chem {
  /// Atoms in one unit of [formula], like Ca(OH)2 -> {Ca: 1, O: 2, H: 2}.
  /// A state mark such as (s), (aq) or (g) at the end is ignored.
  static Map<String, int> atoms(String formula) {
    final f = formula.replaceAll(RegExp(r'\((s|l|g|aq)\)$'), '').replaceAll(' ', '');
    return _Parser(f).group();
  }

  /// Total atoms on one side, given formulas and their coefficients.
  static Map<String, int> side(List<String> formulas, List<int> coefficients) {
    final out = <String, int>{};
    for (var k = 0; k < formulas.length; k++) {
      atoms(formulas[k]).forEach((el, n) => out[el] = (out[el] ?? 0) + n * coefficients[k]);
    }
    return out;
  }

  static const _sub = {
    '0': '₀', '1': '₁', '2': '₂', '3': '₃', '4': '₄',
    '5': '₅', '6': '₆', '7': '₇', '8': '₈', '9': '₉',
  };

  /// H2O -> H₂O. Digits right after a letter, a closing bracket or another
  /// subscript become subscripts; a leading coefficient such as the 2 in
  /// 2H2O stays as it is.
  static String pretty(String formula) {
    final b = StringBuffer();
    var prevSub = false;
    for (var i = 0; i < formula.length; i++) {
      final c = formula[i];
      final prev = i > 0 ? formula[i - 1] : '';
      final digit = _sub.containsKey(c);
      final makeSub = digit && (RegExp(r'[A-Za-z\)]').hasMatch(prev) || prevSub);
      b.write(makeSub ? _sub[c] : c);
      prevSub = makeSub;
    }
    return b.toString();
  }
}

class _Parser {
  _Parser(this.s);
  final String s;
  int i = 0;

  Map<String, int> group() {
    final out = <String, int>{};
    while (i < s.length) {
      final c = s[i];
      if (c == '(') {
        i++;
        final inner = group();
        final n = number();
        inner.forEach((k, v) => out[k] = (out[k] ?? 0) + v * n);
      } else if (c == ')') {
        i++;
        return out;
      } else if (_upper.hasMatch(c)) {
        var el = c;
        i++;
        while (i < s.length && _lower.hasMatch(s[i])) {
          el += s[i++];
        }
        out[el] = (out[el] ?? 0) + number();
      } else {
        i++;
      }
    }
    return out;
  }

  int number() {
    final start = i;
    while (i < s.length && _digit.hasMatch(s[i])) {
      i++;
    }
    return i == start ? 1 : int.parse(s.substring(start, i));
  }

  static final _upper = RegExp(r'[A-Z]');
  static final _lower = RegExp(r'[a-z]');
  static final _digit = RegExp(r'[0-9]');
}
