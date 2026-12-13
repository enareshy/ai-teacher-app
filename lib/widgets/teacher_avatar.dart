import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

enum AvatarMood { idle, listening, thinking, speaking }

/// A friendly animated teacher drawn in code (no image files needed).
/// The mouth moves while [mood] is speaking, the eyes blink, a ring pulses
/// while listening, and dots bounce while thinking.
class TeacherAvatar extends StatefulWidget {
  const TeacherAvatar({super.key, this.size = 140, this.mood = AvatarMood.idle, this.level = 0});
  final double size;
  final AvatarMood mood;

  /// Optional 0..1 loudness (e.g. from the microphone) for the listening ring.
  final double level;

  @override
  State<TeacherAvatar> createState() => _TeacherAvatarState();
}

class _TeacherAvatarState extends State<TeacherAvatar> with TickerProviderStateMixin {
  late final AnimationController _talk =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  Timer? _blinkTimer;
  bool _blink = false;
  final _rand = math.Random();

  @override
  void initState() {
    super.initState();
    _scheduleBlink();
    _apply();
  }

  void _scheduleBlink() {
    _blinkTimer = Timer(Duration(milliseconds: 2200 + _rand.nextInt(2500)), () {
      if (!mounted) return;
      setState(() => _blink = true);
      Timer(const Duration(milliseconds: 140), () {
        if (mounted) setState(() => _blink = false);
      });
      _scheduleBlink();
    });
  }

  void _apply() {
    if (widget.mood == AvatarMood.speaking) {
      _talk.repeat();
    } else {
      _talk.stop();
      _talk.value = 0;
    }
    if (widget.mood == AvatarMood.listening || widget.mood == AvatarMood.thinking) {
      _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void didUpdateWidget(TeacherAvatar old) {
    super.didUpdateWidget(old);
    if (old.mood != widget.mood) _apply();
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _talk.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      label: 'AI teacher, ${widget.mood.name}',
      child: AnimatedBuilder(
        animation: Listenable.merge([_talk, _pulse]),
        builder: (context, _) {
          // A few overlapping waves make the mouth look like natural speech.
          final t = _talk.value * 2 * math.pi;
          final open = widget.mood == AvatarMood.speaking
              ? (0.35 + 0.35 * math.sin(t * 3) + 0.3 * math.sin(t * 7 + 1)).clamp(0.05, 1.0)
              : 0.0;
          return CustomPaint(
            size: Size.square(widget.size),
            painter: _AvatarPainter(
              mouthOpen: open.toDouble(),
              blink: _blink,
              mood: widget.mood,
              pulse: _pulse.value,
              level: widget.level,
              ring: cs.secondary,
              bg: cs.primaryContainer,
            ),
          );
        },
      ),
    );
  }
}

class _AvatarPainter extends CustomPainter {
  _AvatarPainter({
    required this.mouthOpen,
    required this.blink,
    required this.mood,
    required this.pulse,
    required this.level,
    required this.ring,
    required this.bg,
  });
  final double mouthOpen;
  final bool blink;
  final AvatarMood mood;
  final double pulse;
  final double level;
  final Color ring;
  final Color bg;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final c = Offset(s / 2, s / 2);
    final r = s * 0.40;

    if (mood == AvatarMood.listening) {
      final rr = r * (1.08 + 0.10 * pulse + 0.15 * level);
      canvas.drawCircle(c, rr, Paint()..color = ring.withValues(alpha: 0.25));
    }
    canvas.drawCircle(c, r * 1.05, Paint()..color = bg);

    // Hair (back), face, hair bun.
    final hair = Paint()..color = const Color(0xFF2B1B17);
    canvas.drawCircle(c.translate(0, -r * 0.08), r * 0.78, hair);
    canvas.drawCircle(c.translate(0, -r * 0.82), r * 0.24, hair);
    final skin = Paint()..color = const Color(0xFFC98E62);
    canvas.drawOval(Rect.fromCenter(center: c.translate(0, r * 0.08), width: r * 1.25, height: r * 1.45), skin);
    // Fringe
    final fringe = Path()
      ..moveTo(c.dx - r * 0.63, c.dy - r * 0.05)
      ..quadraticBezierTo(c.dx - r * 0.2, c.dy - r * 0.75, c.dx + r * 0.63, c.dy - r * 0.1)
      ..quadraticBezierTo(c.dx + r * 0.3, c.dy - r * 0.85, c.dx - r * 0.63, c.dy - r * 0.05);
    canvas.drawPath(fringe, hair);

    // Bindi
    canvas.drawCircle(c.translate(0, -r * 0.22), r * 0.04, Paint()..color = const Color(0xFFB3261E));

    // Eyes
    final eyeY = c.dy - r * 0.02;
    final eye = Paint()..color = const Color(0xFF1E1A18);
    for (final dx in [-r * 0.26, r * 0.26]) {
      if (blink) {
        canvas.drawLine(Offset(c.dx + dx - r * 0.08, eyeY), Offset(c.dx + dx + r * 0.08, eyeY),
            eye..strokeWidth = r * 0.03);
      } else {
        canvas.drawOval(
            Rect.fromCenter(center: Offset(c.dx + dx, eyeY), width: r * 0.13, height: r * 0.17), eye);
        canvas.drawCircle(Offset(c.dx + dx + r * 0.025, eyeY - r * 0.03), r * 0.025,
            Paint()..color = Colors.white);
      }
    }
    // Glasses
    final frame = Paint()
      ..color = const Color(0xFF0B4F6C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.035;
    for (final dx in [-r * 0.26, r * 0.26]) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(c.dx + dx, eyeY), width: r * 0.36, height: r * 0.28),
              Radius.circular(r * 0.08)),
          frame);
    }
    canvas.drawLine(Offset(c.dx - r * 0.08, eyeY), Offset(c.dx + r * 0.08, eyeY), frame);

    // Cheeks
    final cheek = Paint()..color = const Color(0x33E57373);
    canvas.drawCircle(Offset(c.dx - r * 0.38, c.dy + r * 0.25), r * 0.1, cheek);
    canvas.drawCircle(Offset(c.dx + r * 0.38, c.dy + r * 0.25), r * 0.1, cheek);

    // Mouth: a smile when quiet, an opening oval when talking.
    final mouthC = Offset(c.dx, c.dy + r * 0.42);
    final lip = Paint()..color = const Color(0xFF8E3B2E);
    if (mouthOpen > 0.02) {
      canvas.drawOval(
          Rect.fromCenter(center: mouthC, width: r * (0.30 + 0.06 * mouthOpen), height: r * (0.05 + 0.22 * mouthOpen)),
          lip);
      canvas.drawOval(
          Rect.fromCenter(
              center: mouthC.translate(0, r * 0.03 * mouthOpen),
              width: r * 0.16,
              height: r * 0.06 * mouthOpen),
          Paint()..color = const Color(0xFFE57373));
    } else {
      final smile = Path()
        ..moveTo(mouthC.dx - r * 0.17, mouthC.dy - r * 0.03)
        ..quadraticBezierTo(mouthC.dx, mouthC.dy + r * 0.12, mouthC.dx + r * 0.17, mouthC.dy - r * 0.03);
      canvas.drawPath(
          smile,
          Paint()
            ..color = lip.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.04
            ..strokeCap = StrokeCap.round);
    }

    // Thinking dots
    if (mood == AvatarMood.thinking) {
      for (var i = 0; i < 3; i++) {
        final y = c.dy - r * 1.02 - r * 0.06 * math.sin((pulse + i * 0.33) * math.pi);
        canvas.drawCircle(Offset(c.dx + r * (0.55 + i * 0.16), y), r * 0.05, Paint()..color = ring);
      }
    }
  }

  @override
  bool shouldRepaint(_AvatarPainter o) =>
      o.mouthOpen != mouthOpen || o.blink != blink || o.mood != mood || o.pulse != pulse || o.level != level;
}
