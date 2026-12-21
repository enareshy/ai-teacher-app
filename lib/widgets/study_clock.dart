import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/progress_service.dart';

/// Counts study time for a chapter while [child] is on screen and the app is
/// in front. The time is kept on the phone, per day and chapter, for the
/// progress tracker.
class StudyClock extends StatefulWidget {
  const StudyClock({super.key, required this.chapterId, required this.child});
  final String chapterId;
  final Widget child;

  @override
  State<StudyClock> createState() => _StudyClockState();
}

class _StudyClockState extends State<StudyClock> with WidgetsBindingObserver {
  late final ProgressService _progress = context.read<ProgressService>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _progress.startStudy(widget.chapterId);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _progress.resumeStudy();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _progress.pauseStudy();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _progress.stopStudy(widget.chapterId);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
