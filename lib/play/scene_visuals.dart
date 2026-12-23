import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'chem.dart';

/// Draws one scene's picture on the dark stage. [reveal] says how many of
/// its parts are showing so far; parts pop in as the teacher speaks.
class SceneVisual extends StatelessWidget {
  const SceneVisual({super.key, required this.visual, required this.reveal});
  final Map<String, dynamic> visual;
  final int reveal;

  /// How many parts a visual has, so the player can show them in turn.
  static int parts(Map<String, dynamic> v) {
    switch (v['type']) {
      case 'emojis':
      case 'steps':
        return math.max(1, (v['items'] as List? ?? const []).length);
      case 'bars':
        return math.max(1, (v['items'] as List? ?? const []).length) + (v['note'] != null ? 1 : 0);
      case 'table':
        return math.max(1, (v['rows'] as List? ?? const []).length);
      case 'compare':
        return 3;
      case 'tree':
        return FactorTree.steps(_int(v['n'])).length + 1;
      case 'multiples':
        return 3;
      case 'equation':
        return v['atoms'] == true ? 3 : 2;
      default:
        return 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = visual;
    switch (v['type']) {
      case 'emojis':
        return _Emojis(items: _maps(v['items']), reveal: reveal);
      case 'steps':
        return _Steps(items: _strs(v['items']), reveal: reveal, numbered: v['numbered'] != false, chem: v['chem'] == true);
      case 'compare':
        return _Compare(v: v, reveal: reveal);
      case 'bars':
        return _Bars(v: v, reveal: reveal);
      case 'table':
        return _Table(v: v, reveal: reveal);
      case 'tree':
        return FactorTree(n: _int(v['n']), reveal: reveal);
      case 'multiples':
        return _Multiples(a: _int(v['a']), b: _int(v['b']), reveal: reveal, label: v['label'] as String?);
      case 'equation':
        return _Equation(v: v, reveal: reveal);
      case 'fact':
        return _Fact(v: v);
      default:
        return _Hero(v: v);
    }
  }
}

int _int(Object? o) => o is int ? o : int.tryParse('$o') ?? 0;
List<String> _strs(Object? o) => [for (final x in (o as List? ?? const [])) '$x'];
List<Map<String, dynamic>> _maps(Object? o) =>
    [for (final x in (o as List? ?? const [])) (x as Map).cast<String, dynamic>()];

const _white = Colors.white;
const _soft = Color(0xD9FFFFFF);
const _chip = Color(0x26FFFFFF);
const _good = Color(0xFF7CE38B);
const _warm = Color(0xFFFFC857);

/// Fades and lifts a part in when it first shows.
class Pop extends StatelessWidget {
  const Pop({super.key, required this.child, this.show = true, this.delay = 0});
  final Widget child;
  final bool show;
  final int delay;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: show ? 1 : 0,
      duration: Duration(milliseconds: 420 + delay),
      curve: Curves.easeOut,
      child: AnimatedSlide(
        offset: show ? Offset.zero : const Offset(0, 0.25),
        duration: Duration(milliseconds: 420 + delay),
        curve: Curves.easeOutBack,
        child: child,
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.v});
  final Map<String, dynamic> v;
  @override
  Widget build(BuildContext context) {
    return Pop(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        _Bounce(child: Text(v['emoji'] as String? ?? '✨', style: const TextStyle(fontSize: 64))),
        const SizedBox(height: 8),
        Text(v['text'] as String? ?? '',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _white, fontSize: 28, fontWeight: FontWeight.w700, height: 1.2)),
        if (v['sub'] != null) ...[
          const SizedBox(height: 8),
          Text(v['sub'] as String, textAlign: TextAlign.center, style: const TextStyle(color: _soft, fontSize: 18)),
        ],
      ]),
    );
  }
}

/// A gentle up-and-down float, so the stage never feels frozen.
class _Bounce extends StatefulWidget {
  const _Bounce({required this.child});
  final Widget child;
  @override
  State<_Bounce> createState() => _BounceState();
}

class _BounceState extends State<_Bounce> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Transform.translate(
            offset: Offset(0, -6 * Curves.easeInOut.transform(_c.value)), child: child),
        child: widget.child,
      );
}

class _Emojis extends StatelessWidget {
  const _Emojis({required this.items, required this.reveal});
  final List<Map<String, dynamic>> items;
  final int reveal;

  @override
  Widget build(BuildContext context) {
    // Cards with long words read better as a list of rows.
    final long = items.length >= 3 &&
        items.any((x) => '${x['s'] ?? ''}'.length > 30 || '${x['t'] ?? ''}'.length > 26);
    if (long) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < items.length; i++)
          Pop(
            show: i < reveal,
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 3),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: i == reveal - 1 ? const Color(0x40FFFFFF) : _chip,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(children: [
                Text(items[i]['e'] as String? ?? '•', style: const TextStyle(fontSize: 30)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(items[i]['t'] as String? ?? '',
                        style: const TextStyle(color: _white, fontSize: 17, fontWeight: FontWeight.w700)),
                    if (items[i]['s'] != null)
                      Text(items[i]['s'] as String, style: const TextStyle(color: _soft, fontSize: 15)),
                  ]),
                ),
              ]),
            ),
          ),
      ]);
    }
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 14,
      runSpacing: 14,
      children: [
        for (var i = 0; i < items.length; i++)
          Pop(
            show: i < reveal,
            child: Container(
              width: items.length > 3 ? 140 : 170,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: _chip, borderRadius: BorderRadius.circular(16)),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(items[i]['e'] as String? ?? '•', style: const TextStyle(fontSize: 40)),
                const SizedBox(height: 6),
                Text(items[i]['t'] as String? ?? '',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _white, fontSize: 16, fontWeight: FontWeight.w600)),
                if (items[i]['s'] != null)
                  Text(items[i]['s'] as String,
                      textAlign: TextAlign.center, style: const TextStyle(color: _soft, fontSize: 14)),
              ]),
            ),
          ),
      ],
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.items, required this.reveal, required this.numbered, this.chem = false});
  final bool chem;
  final List<String> items;
  final int reveal;
  final bool numbered;
  @override
  Widget build(BuildContext context) {
    // Long lists get tighter rows so the text stays big enough to read.
    final many = items.length > 4;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < items.length; i++)
          Pop(
            show: i < reveal,
            child: Container(
              margin: EdgeInsets.symmetric(vertical: many ? 2 : 4),
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: many ? 5 : 8),
              decoration: BoxDecoration(
                color: i == reveal - 1 ? const Color(0x40FFFFFF) : _chip,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
                if (numbered)
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    margin: const EdgeInsets.only(right: 10),
                    decoration: const BoxDecoration(color: _warm, shape: BoxShape.circle),
                    child: Text('${i + 1}',
                        style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w800)),
                  ),
                Expanded(
                  child: Text(chem ? Chem.pretty(items[i]) : items[i],
                      style: TextStyle(color: _white, fontSize: many ? 17 : 18, height: 1.2)),
                ),
              ]),
            ),
          ),
      ],
    );
  }
}

class _Compare extends StatelessWidget {
  const _Compare({required this.v, required this.reveal});
  final Map<String, dynamic> v;
  final int reveal;

  Widget _card(Map<String, dynamic> s, bool show, bool points) => Expanded(
        child: Pop(
          show: show,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: _chip, borderRadius: BorderRadius.circular(16)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(s['e'] as String? ?? '', style: const TextStyle(fontSize: 40)),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(s['title'] as String? ?? '',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _white, fontSize: 19, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 6),
              for (final p in _strs(s['points']))
                AnimatedOpacity(
                  opacity: points ? 1 : 0,
                  duration: const Duration(milliseconds: 400),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text('• $p', style: const TextStyle(color: _soft, fontSize: 15)),
                  ),
                ),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l = (v['left'] as Map? ?? const {}).cast<String, dynamic>();
    final r = (v['right'] as Map? ?? const {}).cast<String, dynamic>();
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _card(l, reveal >= 1, reveal >= 3),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 40),
          child: Text(v['vs'] as String? ?? 'vs',
              style: const TextStyle(color: _warm, fontSize: 20, fontWeight: FontWeight.w800)),
        ),
        _card(r, reveal >= 2, reveal >= 3),
      ]),
      if (v['note'] != null)
        Pop(
          show: reveal >= 3,
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(v['note'] as String,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _warm, fontSize: 17, fontWeight: FontWeight.w600)),
          ),
        ),
    ]);
  }
}

class _Bars extends StatelessWidget {
  const _Bars({required this.v, required this.reveal});
  final Map<String, dynamic> v;
  final int reveal;
  @override
  Widget build(BuildContext context) {
    final items = _maps(v['items']);
    final max = items.fold<double>(1, (a, x) => math.max(a, (x['v'] as num).toDouble()));
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (v['title'] != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(v['title'] as String,
              style: const TextStyle(color: _white, fontSize: 18, fontWeight: FontWeight.w700)),
        ),
      for (var i = 0; i < items.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            SizedBox(
              width: 120,
              child: Text(items[i]['t'] as String? ?? '',
                  style: const TextStyle(color: _white, fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                final frac = i < reveal ? (items[i]['v'] as num).toDouble() / max : 0.0;
                return Row(children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    height: 26,
                    width: math.max(4, (box.maxWidth - 110) * frac),
                    decoration: BoxDecoration(
                      color: items[i]['hi'] == true ? _good : _warm,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedOpacity(
                    opacity: i < reveal ? 1 : 0,
                    duration: const Duration(milliseconds: 600),
                    child: Text(items[i]['show'] as String? ?? '${items[i]['v']}',
                        style: const TextStyle(color: _white, fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                ]);
              }),
            ),
          ]),
        ),
      if (v['note'] != null)
        Pop(
          show: reveal > items.length,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(v['note'] as String, style: const TextStyle(color: _soft, fontSize: 15)),
          ),
        ),
    ]);
  }
}

class _Table extends StatelessWidget {
  const _Table({required this.v, required this.reveal});
  final Map<String, dynamic> v;
  final int reveal;
  @override
  Widget build(BuildContext context) {
    final head = _strs(v['head']);
    final rows = [for (final r in (v['rows'] as List? ?? const [])) _strs(r)];
    const hs = TextStyle(color: _warm, fontSize: 15, fontWeight: FontWeight.w700);
    const cs = TextStyle(color: _white, fontSize: 16);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (v['title'] != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(v['title'] as String,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _white, fontSize: 18, fontWeight: FontWeight.w700)),
        ),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        border: TableBorder.symmetric(inside: const BorderSide(color: Color(0x33FFFFFF))),
        children: [
          TableRow(children: [
            for (final h in head)
              Padding(
                padding: const EdgeInsets.all(6),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 120),
                  child: Text(h, style: hs, textAlign: TextAlign.center),
                ),
              ),
          ]),
          for (var i = 0; i < rows.length; i++)
            TableRow(
              decoration: BoxDecoration(color: i == reveal - 1 ? const Color(0x33FFFFFF) : null),
              children: [
                for (final c in rows[i])
                  Padding(
                    padding: const EdgeInsets.all(6),
                    child: AnimatedOpacity(
                      opacity: i < reveal ? 1 : 0,
                      duration: const Duration(milliseconds: 450),
                      child: Text(v['chem'] == true ? Chem.pretty(c) : c, style: cs, textAlign: TextAlign.center),
                    ),
                  ),
              ],
            ),
        ],
      ),
      ),
      if (v['source'] != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(v['source'] as String, style: const TextStyle(color: _soft, fontSize: 12)),
        ),
    ]);
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.v});
  final Map<String, dynamic> v;
  @override
  Widget build(BuildContext context) {
    return Pop(
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _chip,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _warm, width: 2),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(v['emoji'] as String? ?? '💡', style: const TextStyle(fontSize: 40)),
          const SizedBox(height: 6),
          Text(v['chem'] == true ? Chem.pretty(v['text'] as String? ?? '') : v['text'] as String? ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _white, fontSize: 22, fontWeight: FontWeight.w700, height: 1.3)),
          if (v['sub'] != null) ...[
            const SizedBox(height: 6),
            Text(v['sub'] as String, textAlign: TextAlign.center, style: const TextStyle(color: _soft, fontSize: 16)),
          ],
        ]),
      ),
    );
  }
}

/// Breaking a number into primes, one split at a time.
class FactorTree extends StatelessWidget {
  const FactorTree({super.key, required this.n, required this.reveal});
  final int n;
  final int reveal;

  /// Each split as (prime, what is left).
  static List<(int, int)> steps(int n) {
    final out = <(int, int)>[];
    var m = n;
    var p = 2;
    while (m > 1 && p * p <= m) {
      if (m % p == 0) {
        out.add((p, m ~/ p));
        m ~/= p;
      } else {
        p++;
      }
    }
    return out;
  }

  /// 3825 -> 3² × 5² × 17
  static String powers(int n) {
    final s = steps(n);
    final primes = [for (final x in s) x.$1, if (s.isNotEmpty) s.last.$2 else n];
    final counts = <int, int>{};
    for (final p in primes) {
      counts[p] = (counts[p] ?? 0) + 1;
    }
    const sup = {'0': '⁰', '1': '¹', '2': '²', '3': '³', '4': '⁴', '5': '⁵', '6': '⁶', '7': '⁷', '8': '⁸', '9': '⁹'};
    return [
      for (final e in counts.entries)
        e.value == 1 ? '${e.key}' : '${e.key}${'${e.value}'.split('').map((d) => sup[d]).join()}'
    ].join(' × ');
  }

  @override
  Widget build(BuildContext context) {
    final s = steps(n);
    Widget node(int v, {bool prime = false, bool big = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: prime ? _good : _chip,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text('$v',
              style: TextStyle(
                  color: prime ? Colors.black87 : _white, fontSize: big ? 22 : 18, fontWeight: FontWeight.w800)),
        );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      node(n, big: true),
      for (var i = 0; i < s.length; i++)
        Pop(
          show: i < reveal,
          child: Padding(
            padding: EdgeInsets.only(left: 18.0 + i * 26, top: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.subdirectory_arrow_right, color: _soft, size: 20),
              const SizedBox(width: 4),
              node(s[i].$1, prime: true),
              const Text('  ×  ', style: TextStyle(color: _soft, fontSize: 18, fontWeight: FontWeight.w700)),
              node(s[i].$2, prime: i == s.length - 1),
            ]),
          ),
        ),
      Pop(
        show: reveal > s.length,
        child: Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text('$n = ${powers(n)}',
              style: const TextStyle(color: _warm, fontSize: 22, fontWeight: FontWeight.w800)),
        ),
      ),
    ]);
  }
}

class _Multiples extends StatelessWidget {
  const _Multiples({required this.a, required this.b, required this.reveal, this.label});
  final int a;
  final int b;
  final int reveal;
  final String? label;

  static int gcd(int x, int y) => y == 0 ? x : gcd(y, x % y);

  @override
  Widget build(BuildContext context) {
    final lcm = a ~/ gcd(a, b) * b;
    Widget row(int k) {
      final count = (lcm ~/ k) + 1;
      return Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(
            width: 70,
            child: Text('Every $k', style: const TextStyle(color: _soft, fontSize: 14, fontWeight: FontWeight.w600))),
        for (var i = 1; i <= count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 500),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: reveal >= 3 && (i * k) % a == 0 && (i * k) % b == 0 ? _good : _chip,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text('${i * k}',
                style: TextStyle(
                    color: reveal >= 3 && (i * k) % a == 0 && (i * k) % b == 0 ? Colors.black87 : _white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700)),
          ),
      ]);
    }

    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Pop(show: reveal >= 1, child: row(a)),
      const SizedBox(height: 10),
      Pop(show: reveal >= 2, child: row(b)),
      const SizedBox(height: 12),
      Pop(
        show: reveal >= 3,
        child: Text(label ?? 'They meet first at $lcm. LCM($a, $b) = $lcm',
            style: const TextStyle(color: _warm, fontSize: 19, fontWeight: FontWeight.w800)),
      ),
    ]);
  }
}

class _Equation extends StatelessWidget {
  const _Equation({required this.v, required this.reveal});
  final Map<String, dynamic> v;
  final int reveal;

  static List<(int, String)> _side(Object? o) => [
        for (final x in (o as List? ?? const []))
          x is Map ? (_int(x['c'] ?? 1), '${x['f']}') : (1, '$x'),
      ];

  @override
  Widget build(BuildContext context) {
    final left = _side(v['left']);
    final right = _side(v['right']);
    String show(List<(int, String)> s) =>
        s.map((t) => '${t.$1 == 1 ? '' : t.$1}${Chem.pretty(t.$2)}').join(' + ');
    const big = TextStyle(color: _white, fontSize: 26, fontWeight: FontWeight.w700);
    final l = Chem.side([for (final t in left) t.$2], [for (final t in left) t.$1]);
    final r = Chem.side([for (final t in right) t.$2], [for (final t in right) t.$1]);
    final els = {...l.keys, ...r.keys}.toList();
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.center, children: [
        Pop(show: reveal >= 1, child: Text(show(left), style: big)),
        Pop(
          show: reveal >= 2,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (v['cond'] != null) Text(v['cond'] as String, style: const TextStyle(color: _warm, fontSize: 13)),
              const Text('→', style: TextStyle(color: _warm, fontSize: 30, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
        Pop(show: reveal >= 2, child: Text(show(right), style: big)),
      ]),
      if (v['name'] != null)
        Pop(
          show: reveal >= 2,
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(v['name'] as String, textAlign: TextAlign.center, style: const TextStyle(color: _soft, fontSize: 16)),
          ),
        ),
      if (v['atoms'] == true)
        Pop(
          show: reveal >= 3,
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
              for (final e in els)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                      color: l[e] == r[e] ? const Color(0x557CE38B) : const Color(0x55FF6B6B),
                      borderRadius: BorderRadius.circular(10)),
                  child: Text('$e: ${l[e] ?? 0} | ${r[e] ?? 0} ${l[e] == r[e] ? '✓' : '✗'}',
                      style: const TextStyle(color: _white, fontSize: 15, fontWeight: FontWeight.w700)),
                ),
            ]),
          ),
        ),
    ]);
  }
}
