import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'chem.dart';
import 'scene_visuals.dart';

/// Everything a challenge needs from the level around it.
class GameProps {
  const GameProps({required this.game, required this.onMistake, required this.onWin, required this.colour});
  final Map<String, dynamic> game;

  /// A wrong move: costs a heart. The game says why it was wrong.
  final VoidCallback onMistake;
  final VoidCallback onWin;
  final Color colour;
}

/// Picks the right game for a level.
Widget buildGame(GameProps p, {Key? key}) {
  switch (p.game['type']) {
    case 'sort':
      return SortGame(props: p, key: key);
    case 'order':
      return OrderGame(props: p, key: key);
    case 'tree':
      return TreeGame(props: p, key: key);
    case 'balance':
      return BalanceGame(props: p, key: key);
    case 'input':
      return InputGame(props: p, key: key);
    default:
      return QuizGame(props: p, key: key);
  }
}

List<Map<String, dynamic>> _maps(Object? o) =>
    [for (final x in (o as List? ?? const [])) (x as Map).cast<String, dynamic>()];
List<String> _strs(Object? o) => [for (final x in (o as List? ?? const [])) '$x'];

/// The teacher's line above a game, and feedback after each move.
class TeacherSays extends StatelessWidget {
  const TeacherSays({super.key, required this.text, this.tone = 0});
  final String text;

  /// 0 neutral, 1 right, -1 wrong.
  final int tone;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final bg = tone > 0
        ? const Color(0xFFDDF5E1)
        : tone < 0
            ? const Color(0xFFFDE2DF)
            : t.colorScheme.surfaceContainerHighest;
    final icon = tone > 0 ? '✅' : (tone < 0 ? '🤔' : '👩‍🏫');
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(icon, style: const TextStyle(fontSize: 22)),
        const SizedBox(width: 10),
        Expanded(
            child: Text(text,
                style: t.textTheme.bodyLarge?.copyWith(color: tone == 0 ? null : Colors.black87))),
      ]),
    );
  }
}

/// A row of dots for how far through a game the student is.
class _Dots extends StatelessWidget {
  const _Dots({required this.done, required this.total, required this.colour});
  final int done;
  final int total;
  final Color colour;
  @override
  Widget build(BuildContext context) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < total; i++)
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.all(3),
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < done ? colour : Theme.of(context).colorScheme.outlineVariant),
          ),
      ]);
}

// ---------------------------------------------------------------- quiz

class QuizGame extends StatefulWidget {
  const QuizGame({super.key, required this.props});
  final GameProps props;
  @override
  State<QuizGame> createState() => _QuizGameState();
}

class _QuizGameState extends State<QuizGame> {
  int q = 0;
  int? picked;
  final wrong = <int>{};
  bool right = false;

  List<Map<String, dynamic>> get qs => _maps(widget.props.game['qs']);

  void _pick(int i) {
    if (right) return;
    final cur = qs[q];
    if (i == (cur['a'] as num).toInt()) {
      setState(() {
        picked = i;
        right = true;
      });
    } else {
      setState(() {
        picked = i;
        wrong.add(i);
      });
      widget.props.onMistake();
    }
  }

  void _next() {
    if (q + 1 >= qs.length) {
      widget.props.onWin();
      return;
    }
    setState(() {
      q++;
      picked = null;
      right = false;
      wrong.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cur = qs[q];
    final opts = _strs(cur['opts']);
    String say;
    var tone = 0;
    if (right) {
      say = cur['why'] as String? ?? 'Yes!';
      tone = 1;
    } else if (picked != null) {
      final hints = cur['hints'];
      say = hints is Map && hints['$picked'] != null
          ? '${hints['$picked']}'
          : (cur['hint'] as String? ?? 'Not quite. Think again and try another answer.');
      tone = -1;
    } else {
      say = q == 0 ? (widget.props.game['intro'] as String? ?? 'Choose the best answer.') : 'Next one!';
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Dots(done: q + (right ? 1 : 0), total: qs.length, colour: widget.props.colour),
      TeacherSays(text: say, tone: tone),
      const SizedBox(height: 6),
      if (cur['emoji'] != null)
        Center(child: Text(cur['emoji'] as String, style: const TextStyle(fontSize: 44))),
      Text(cur['q'] as String, style: t.textTheme.titleLarge),
      const SizedBox(height: 10),
      for (var i = 0; i < opts.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              backgroundColor: right && i == picked
                  ? const Color(0xFFDDF5E1)
                  : wrong.contains(i)
                      ? const Color(0xFFFDE2DF)
                      : null,
              foregroundColor: right && i == picked || wrong.contains(i) ? Colors.black87 : null,
            ),
            onPressed: wrong.contains(i) ? null : () => _pick(i),
            child: Text(cur['chem'] == true ? Chem.pretty(opts[i]) : opts[i],
                style: const TextStyle(fontSize: 16)),
          ),
        ),
      if (right)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: FilledButton.icon(
            onPressed: _next,
            icon: const Icon(Icons.arrow_forward),
            label: Text(q + 1 >= qs.length ? 'Finish' : 'Next'),
          ),
        ),
    ]);
  }
}

// ---------------------------------------------------------------- sort

class SortGame extends StatefulWidget {
  const SortGame({super.key, required this.props});
  final GameProps props;
  @override
  State<SortGame> createState() => _SortGameState();
}

class _SortGameState extends State<SortGame> {
  late final List<Map<String, dynamic>> items = _maps(widget.props.game['items']);
  late final List<String> bins = _strs(widget.props.game['bins']);
  late final List<List<String>> placed = [for (final _ in bins) <String>[]];
  int at = 0;
  String? say;
  int tone = 0;
  int shake = 0;

  void _drop(int bin) {
    if (at >= items.length) return;
    final it = items[at];
    if ((it['bin'] as num).toInt() == bin) {
      setState(() {
        placed[bin].add(it['t'] as String);
        say = it['why'] as String? ?? 'Right!';
        tone = 1;
        at++;
      });
      if (at >= items.length) {
        Future<void>.delayed(const Duration(milliseconds: 900), () {
          if (mounted) widget.props.onWin();
        });
      }
    } else {
      setState(() {
        say = it['hint'] as String? ?? 'Not that one. Look again: ${it['why'] ?? ''}';
        tone = -1;
        shake++;
      });
      widget.props.onMistake();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final done = at >= items.length;
    final cur = done ? null : items[at];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Dots(done: at, total: items.length, colour: widget.props.colour),
      TeacherSays(text: say ?? (widget.props.game['intro'] as String? ?? 'Sort each card.'), tone: tone),
      const SizedBox(height: 8),
      Center(
        child: TweenAnimationBuilder<double>(
          key: ValueKey('shake$shake'),
          tween: Tween(begin: shake == 0 ? 0 : 1, end: 0),
          duration: const Duration(milliseconds: 450),
          builder: (_, v, child) => Transform.translate(offset: Offset(math.sin(v * 18) * 10 * v, 0), child: child),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Container(
              key: ValueKey(at),
              constraints: const BoxConstraints(minWidth: 220, maxWidth: 420),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: widget.props.colour,
                borderRadius: BorderRadius.circular(18),
                boxShadow: const [BoxShadow(blurRadius: 10, color: Color(0x33000000), offset: Offset(0, 4))],
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (cur?['e'] != null) Text(cur!['e'] as String, style: const TextStyle(fontSize: 36)),
                Text(
                  done ? 'All sorted! 🎉' : (widget.props.game['chem'] == true ? Chem.pretty(cur!['t'] as String) : cur!['t'] as String),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700),
                ),
              ]),
            ),
          ),
        ),
      ),
      const SizedBox(height: 14),
      Text('Tap where it belongs', textAlign: TextAlign.center, style: t.textTheme.labelMedium),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
        for (var b = 0; b < bins.length; b++)
          SizedBox(
            width: bins.length > 2 ? 160 : 200,
            child: Material(
              color: t.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: done ? null : () => _drop(b),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(bins[b], textAlign: TextAlign.center, style: t.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    for (final p in placed[b])
                      Text(widget.props.game['chem'] == true ? Chem.pretty(p) : p,
                          textAlign: TextAlign.center, style: t.textTheme.bodySmall),
                  ]),
                ),
              ),
            ),
          ),
      ]),
    ]);
  }
}

// ---------------------------------------------------------------- order

class OrderGame extends StatefulWidget {
  const OrderGame({super.key, required this.props});
  final GameProps props;
  @override
  State<OrderGame> createState() => _OrderGameState();
}

class _OrderGameState extends State<OrderGame> {
  late final List<String> steps = _strs(widget.props.game['steps']);
  late final List<int> pool = List<int>.generate(steps.length, (i) => i)..shuffle(math.Random(steps.length * 7 + 3));
  final built = <int>[];
  String? say;
  int tone = 0;

  void _tap(int i) {
    if (i == built.length) {
      setState(() {
        built.add(i);
        pool.remove(i);
        say = built.length == steps.length ? (widget.props.game['done'] as String? ?? 'Perfect order!') : 'Yes. What comes next?';
        tone = 1;
      });
      if (built.length == steps.length) {
        Future<void>.delayed(const Duration(milliseconds: 900), () {
          if (mounted) widget.props.onWin();
        });
      }
    } else {
      final hints = _strs(widget.props.game['hints']);
      setState(() {
        say = built.length < hints.length && hints[built.length].isNotEmpty
            ? hints[built.length]
            : 'Not yet. Which step must come before that one?';
        tone = -1;
      });
      widget.props.onMistake();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TeacherSays(text: say ?? (widget.props.game['intro'] as String? ?? 'Put the steps in order.'), tone: tone),
      const SizedBox(height: 6),
      for (var k = 0; k < built.length; k++)
        Pop(
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFFDDF5E1), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              CircleAvatar(radius: 13, backgroundColor: widget.props.colour, child: Text('${k + 1}', style: const TextStyle(color: Colors.white, fontSize: 12))),
              const SizedBox(width: 10),
              Expanded(child: Text(steps[built[k]], style: const TextStyle(color: Colors.black87, fontSize: 15))),
            ]),
          ),
        ),
      if (pool.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text('Tap the next step', style: t.textTheme.labelMedium),
        const SizedBox(height: 4),
        for (final i in pool)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                  alignment: Alignment.centerLeft, padding: const EdgeInsets.all(12)),
              onPressed: () => _tap(i),
              child: Text(steps[i], style: const TextStyle(fontSize: 15)),
            ),
          ),
      ],
    ]);
  }
}

// ---------------------------------------------------------------- factor tree

class TreeGame extends StatefulWidget {
  const TreeGame({super.key, required this.props});
  final GameProps props;
  @override
  State<TreeGame> createState() => _TreeGameState();
}

class _TreeGameState extends State<TreeGame> {
  late final List<int> numbers = [for (final n in (widget.props.game['numbers'] as List)) (n as num).toInt()];
  int k = 0;
  int split = 0;
  String? say;
  int tone = 0;

  static bool isPrime(int n) {
    if (n < 2) return false;
    for (var p = 2; p * p <= n; p++) {
      if (n % p == 0) return false;
    }
    return true;
  }

  int get n => numbers[k];
  List<(int, int)> get steps => FactorTree.steps(n);
  int get left => split == 0 ? n : steps[split - 1].$2;
  bool get numberDone => split >= steps.length;

  void _try(int p) {
    if (numberDone) return;
    // Any prime that divides what is left is fine; the tree is drawn with
    // primes in increasing order, so the smallest one is the expected pick.
    if (left % p == 0) {
      final smallest = steps[split].$1;
      setState(() {
        if (p != smallest) {
          say = 'Yes, $p divides $left. Let\'s take the smaller prime $smallest first, so the primes come out in order.';
        } else {
          say = '$left ÷ $p = ${left ~/ p}. ${isPrime(left ~/ p) ? '${left ~/ p} is prime, so this branch stops.' : 'Keep breaking ${left ~/ p}.'}';
        }
        tone = 1;
        split++;
      });
    } else {
      setState(() {
        say = '$p does not divide $left exactly (it leaves ${left % p}). Try another prime.';
        tone = -1;
      });
      widget.props.onMistake();
    }
  }

  void _nextNumber() {
    if (k + 1 >= numbers.length) {
      widget.props.onWin();
      return;
    }
    setState(() {
      k++;
      split = 0;
      say = null;
      tone = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    const primes = [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Dots(done: k + (numberDone ? 1 : 0), total: numbers.length, colour: widget.props.colour),
      TeacherSays(
        text: numberDone
            ? 'Cracked it! $n = ${FactorTree.powers(n)}. Only one prime code exists for $n.'
            : (say ?? (widget.props.game['intro'] as String? ?? 'Which prime divides $left?')),
        tone: numberDone ? 1 : tone,
      ),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: widget.props.colour, borderRadius: BorderRadius.circular(16)),
        child: FactorTree(n: n, reveal: split + (numberDone ? 1 : 0)),
      ),
      const SizedBox(height: 10),
      if (!numberDone) ...[
        Text('Which prime divides $left?', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
          for (final p in primes)
            ActionChip(
              label: Text('$p', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              onPressed: () => _try(p),
            ),
        ]),
      ] else
        FilledButton.icon(
          onPressed: _nextNumber,
          icon: const Icon(Icons.arrow_forward),
          label: Text(k + 1 >= numbers.length ? 'Finish' : 'Next number'),
        ),
    ]);
  }
}

// ---------------------------------------------------------------- balance

class BalanceGame extends StatefulWidget {
  const BalanceGame({super.key, required this.props});
  final GameProps props;
  @override
  State<BalanceGame> createState() => _BalanceGameState();
}

class _BalanceGameState extends State<BalanceGame> {
  late final List<Map<String, dynamic>> eqs = _maps(widget.props.game['eqs']);
  int k = 0;
  late List<int> coef = _ones();
  bool solved = false;
  String? say;
  int tone = 0;

  List<String> get left => _strs(eqs[k]['left']);
  List<String> get right => _strs(eqs[k]['right']);
  List<int> _ones() => List.filled(_strs(eqs[k]['left']).length + _strs(eqs[k]['right']).length, 1);

  static int _gcd(int a, int b) => b == 0 ? a : _gcd(b, a % b);

  void _check() {
    final l = Chem.side(left, coef.sublist(0, left.length));
    final r = Chem.side(right, coef.sublist(left.length));
    final off = [for (final e in {...l.keys, ...r.keys}) if (l[e] != r[e]) e];
    final g = coef.reduce(_gcd);
    if (off.isEmpty && g == 1) {
      setState(() {
        solved = true;
        say = eqs[k]['why'] as String? ?? 'Balanced! Same atoms on both sides.';
        tone = 1;
      });
    } else if (off.isEmpty) {
      setState(() {
        say = 'It balances, but every number can be divided by $g. Use the smallest whole numbers.';
        tone = -1;
      });
      widget.props.onMistake();
    } else {
      setState(() {
        say = '${off.join(', ')} ${off.length == 1 ? 'is' : 'are'} not equal yet: '
            '${off.map((e) => '$e ${l[e] ?? 0} on the left, ${r[e] ?? 0} on the right').join('; ')}.';
        tone = -1;
      });
      widget.props.onMistake();
    }
  }

  void _next() {
    if (k + 1 >= eqs.length) {
      widget.props.onWin();
      return;
    }
    setState(() {
      k++;
      coef = _ones();
      solved = false;
      say = null;
      tone = 0;
    });
  }

  Widget _term(int i, String f) {
    final t = Theme.of(context);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: 'More ${Chem.pretty(f)}',
        onPressed: solved || coef[i] >= 9 ? null : () => setState(() => coef[i]++),
        icon: const Icon(Icons.keyboard_arrow_up),
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: t.colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
        child: Text('${coef[i]} ${Chem.pretty(f)}',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: t.colorScheme.onSurface)),
      ),
      IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: 'Less ${Chem.pretty(f)}',
        onPressed: solved || coef[i] <= 1 ? null : () => setState(() => coef[i]--),
        icon: const Icon(Icons.keyboard_arrow_down),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final l = Chem.side(left, coef.sublist(0, left.length));
    final r = Chem.side(right, coef.sublist(left.length));
    final els = {...l.keys, ...r.keys}.toList();
    final plus = Text(' + ', style: Theme.of(context).textTheme.titleLarge);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Dots(done: k + (solved ? 1 : 0), total: eqs.length, colour: widget.props.colour),
      TeacherSays(
          text: say ??
              (k == 0
                  ? (widget.props.game['intro'] as String? ?? 'Change the numbers in front until both sides have the same atoms.')
                  : (eqs[k]['name'] as String? ?? 'Balance this one.')),
          tone: tone),
      if (eqs[k]['name'] != null && k == 0)
        Text(eqs[k]['name'] as String, textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelLarge),
      Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (var i = 0; i < left.length; i++) ...[if (i > 0) plus, _term(i, left[i])],
        Text('  →  ', style: Theme.of(context).textTheme.headlineSmall),
        for (var i = 0; i < right.length; i++) ...[if (i > 0) plus, _term(left.length + i, right[i])],
      ]),
      const SizedBox(height: 8),
      // The scale: one chip per element, green when both sides match.
      Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
        for (final e in els)
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: l[e] == r[e] ? const Color(0xFFDDF5E1) : const Color(0xFFFFF1D6),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text('$e  ${l[e] ?? 0} ${l[e] == r[e] ? '=' : '≠'} ${r[e] ?? 0}',
                style: const TextStyle(color: Colors.black87, fontSize: 17, fontWeight: FontWeight.w700)),
          ),
      ]),
      const SizedBox(height: 12),
      solved
          ? FilledButton.icon(
              onPressed: _next,
              icon: const Icon(Icons.arrow_forward),
              label: Text(k + 1 >= eqs.length ? 'Finish' : 'Next equation'))
          : FilledButton.icon(onPressed: _check, icon: const Icon(Icons.balance), label: const Text('Check balance')),
    ]);
  }
}

// ---------------------------------------------------------------- typed answer

class InputGame extends StatefulWidget {
  const InputGame({super.key, required this.props});
  final GameProps props;
  @override
  State<InputGame> createState() => _InputGameState();
}

class _InputGameState extends State<InputGame> {
  late final List<Map<String, dynamic>> qs = _maps(widget.props.game['qs']);
  int q = 0;
  bool right = false;
  int tries = 0;
  String? say;
  int tone = 0;
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s,₹]|rs\.?'), '');

  void _check() {
    final cur = qs[q];
    final ok = [cur['a'], ...(cur['also'] as List? ?? const [])].map((x) => _norm('$x')).contains(_norm(_c.text));
    if (ok) {
      setState(() {
        right = true;
        say = cur['why'] as String? ?? 'Correct!';
        tone = 1;
      });
    } else {
      tries++;
      setState(() {
        say = tries >= 2 && cur['show'] != false
            ? '${cur['hint'] ?? 'Look again.'} The answer is ${cur['a']}.'
            : (cur['hint'] as String? ?? 'Not quite. Check your working and try again.');
        tone = -1;
        if (tries >= 2) right = true;
      });
      widget.props.onMistake();
    }
  }

  void _next() {
    if (q + 1 >= qs.length) {
      widget.props.onWin();
      return;
    }
    setState(() {
      q++;
      right = false;
      tries = 0;
      say = null;
      tone = 0;
      _c.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final cur = qs[q];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Dots(done: q + (right ? 1 : 0), total: qs.length, colour: widget.props.colour),
      TeacherSays(
          text: say ?? (q == 0 ? (widget.props.game['intro'] as String? ?? 'Work it out and type your answer.') : 'Next one!'),
          tone: tone),
      if (cur['emoji'] != null) Center(child: Text(cur['emoji'] as String, style: const TextStyle(fontSize: 44))),
      Text(cur['q'] as String, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: TextField(
            controller: _c,
            enabled: !right,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: cur['label'] as String? ?? 'Your answer'),
            onSubmitted: (_) => _check(),
          ),
        ),
        const SizedBox(width: 8),
        right
            ? FilledButton(onPressed: _next, child: Text(q + 1 >= qs.length ? 'Finish' : 'Next'))
            : FilledButton(onPressed: _check, child: const Text('Check')),
      ]),
    ]);
  }
}
