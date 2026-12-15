import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/achievements.dart';
import '../services/rewards_service.dart';

/// Shows a short, cheerful banner at the top of the app when the student
/// earns a badge, reaches a new level or meets the daily goal.
class CelebrationHost extends StatefulWidget {
  const CelebrationHost({super.key, required this.child});
  final Widget child;

  @override
  State<CelebrationHost> createState() => _CelebrationHostState();
}

class _CelebrationHostState extends State<CelebrationHost> with SingleTickerProviderStateMixin {
  final List<Celebration> _queue = [];
  Celebration? _now;
  Timer? _timer;
  RewardsService? _rewards;
  late final AnimationController _anim =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = context.read<RewardsService>();
    if (r != _rewards) {
      _rewards?.removeListener(_check);
      _rewards = r..addListener(_check);
    }
  }

  void _check() {
    final r = _rewards;
    if (r == null || !r.hasCelebrations) return;
    _queue.addAll(r.takeCelebrations());
    if (_now == null) _next();
  }

  void _next() {
    if (!mounted) return;
    if (_queue.isEmpty) {
      setState(() => _now = null);
      return;
    }
    setState(() => _now = _queue.removeAt(0));
    _anim.forward(from: 0);
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 3600), _dismiss);
  }

  Future<void> _dismiss() async {
    _timer?.cancel();
    if (!mounted) return;
    await _anim.reverse();
    _next();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _rewards?.removeListener(_check);
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _now;
    return Stack(children: [
      widget.child,
      if (c != null)
        Positioned(
          left: 12,
          right: 12,
          top: 0,
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, -1.4), end: Offset.zero)
                      .animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutBack)),
                  child: Material(
                    elevation: 8,
                    borderRadius: BorderRadius.circular(18),
                    color: const Color(0xFFFFF3C4),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: _dismiss,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        child: Row(children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: const Color(0xFFFFB300),
                            child: Icon(c.icon, color: Colors.white, size: 28),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                              Text(c.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF5D4037))),
                              const SizedBox(height: 2),
                              Text(c.message, style: const TextStyle(fontSize: 13, color: Color(0xFF6D4C41))),
                            ]),
                          ),
                          const Icon(Icons.celebration, color: Color(0xFFFF8F00)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}
