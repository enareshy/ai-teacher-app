import 'package:material_ui/material_ui.dart';

import '../models/practice.dart';

/// Runs a set of tap-to-answer questions, one at a time, marked at once.
/// A wrong first try shows the hint and allows one more try; after that the
/// right answer and a short explanation are shown.
class QuizRunner extends StatefulWidget {
  const QuizRunner({
    super.key,
    required this.questions,
    required this.onAnswered,
    required this.onFinished,
    this.finishedNote,
  });

  final List<PracticeQuestion> questions;

  /// Called once per question: [correct] is true only for a right first try.
  final Future<void> Function(PracticeQuestion q, bool correct, String given) onAnswered;
  final VoidCallback onFinished;
  final String? finishedNote;

  @override
  State<QuizRunner> createState() => _QuizRunnerState();
}

class _QuizRunnerState extends State<QuizRunner> {
  int _index = 0;
  int _rightFirstTry = 0;
  final Set<int> _wrong = {};
  int? _correctPicked;
  bool _hintShown = false;
  bool _revealed = false;
  bool _finished = false;

  PracticeQuestion get _q => widget.questions[_index];

  Future<void> _pick(int i) async {
    if (_revealed || _wrong.contains(i)) return;
    final firstTry = _wrong.isEmpty;
    if (i == _q.answer) {
      setState(() {
        _correctPicked = i;
        _revealed = true;
        if (firstTry) _rightFirstTry++;
      });
      if (firstTry) await widget.onAnswered(_q, true, _q.options[i]);
    } else {
      setState(() {
        _wrong.add(i);
        _hintShown = true;
        if (!firstTry) _revealed = true;
      });
      if (firstTry) await widget.onAnswered(_q, false, _q.options[i]);
    }
  }

  void _next() {
    if (_index + 1 >= widget.questions.length) {
      setState(() => _finished = true);
      return;
    }
    setState(() {
      _index++;
      _wrong.clear();
      _correctPicked = null;
      _hintShown = false;
      _revealed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    if (_finished) {
      final n = widget.questions.length;
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Icon(_rightFirstTry == n ? Icons.emoji_events_outlined : Icons.check_circle_outline,
              size: 56, color: cs.secondary),
          const SizedBox(height: 12),
          Text('You got $_rightFirstTry of $n right on the first try.',
              textAlign: TextAlign.center, style: t.textTheme.titleLarge),
          if (widget.finishedNote != null && _rightFirstTry < n) ...[
            const SizedBox(height: 8),
            Text(widget.finishedNote!, textAlign: TextAlign.center, style: t.textTheme.bodyMedium),
          ],
          const SizedBox(height: 20),
          FilledButton(onPressed: widget.onFinished, child: const Text('Done')),
        ],
      );
    }
    final q = _q;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        LinearProgressIndicator(value: (_index + 1) / widget.questions.length),
        const SizedBox(height: 8),
        Text('Question ${_index + 1} of ${widget.questions.length}', style: t.textTheme.labelLarge),
        const SizedBox(height: 12),
        Text(q.q, style: t.textTheme.titleMedium),
        const SizedBox(height: 16),
        for (var i = 0; i < q.options.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _OptionButton(
              text: q.options[i],
              state: _correctPicked == i || (_revealed && i == q.answer)
                  ? _OptState.right
                  : _wrong.contains(i)
                      ? _OptState.wrong
                      : _OptState.open,
              onTap: _revealed ? null : () => _pick(i),
            ),
          ),
        if (!_hintShown && !_revealed && q.hint.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _hintShown = true),
              icon: const Icon(Icons.lightbulb_outline),
              label: const Text('Show a hint'),
            ),
          ),
        if (_hintShown && !_revealed && q.hint.isNotEmpty)
          _Note(
            icon: Icons.lightbulb_outline,
            title: _wrong.isEmpty ? 'Hint' : 'Not quite. Here is a hint, try once more.',
            text: q.hint,
            color: cs.secondaryContainer,
          ),
        if (_revealed) ...[
          _Note(
            icon: _correctPicked != null ? Icons.check_circle : Icons.info_outline,
            title: _correctPicked != null
                ? (_wrong.isEmpty ? 'Right!' : 'Right on the second try.')
                : 'The answer is: ${q.answerText}',
            text: q.explain,
            color: _correctPicked != null ? Colors.green.withValues(alpha: 0.15) : cs.surfaceContainerHighest,
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _next,
            child: Text(_index + 1 >= widget.questions.length ? 'See my score' : 'Next question'),
          ),
        ],
      ],
    );
  }
}

enum _OptState { open, right, wrong }

class _OptionButton extends StatelessWidget {
  const _OptionButton({required this.text, required this.state, this.onTap});
  final String text;
  final _OptState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (Color? bg, IconData? icon) = switch (state) {
      _OptState.right => (Colors.green.withValues(alpha: 0.18), Icons.check),
      _OptState.wrong => (cs.errorContainer, Icons.close),
      _OptState.open => (null, null),
    };
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        backgroundColor: bg,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      onPressed: onTap ?? () {},
      child: Row(
        children: [
          Expanded(child: Text(text, style: TextStyle(color: cs.onSurface))),
          if (icon != null) Icon(icon, size: 20),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.title, required this.text, required this.color});
  final IconData icon;
  final String title;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.textTheme.titleSmall),
                if (text.isNotEmpty) ...[const SizedBox(height: 4), Text(text)],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
