import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/practice.dart';
import '../services/progress_service.dart';
import '../services/rewards_service.dart';
import '../widgets/quiz_runner.dart';
import '../layout.dart';

/// Revise today: a short daily set of questions the student missed before.
/// Works without the internet: everything it needs is saved on the phone.
class ReviseScreen extends StatefulWidget {
  const ReviseScreen({super.key});

  @override
  State<ReviseScreen> createState() => _ReviseScreenState();
}

class _ReviseScreenState extends State<ReviseScreen> {
  late final List<PracticeQuestion> _set = context.read<ProgressService>().dueToday();

  @override
  Widget build(BuildContext context) {
    final progress = context.read<ProgressService>();
    return Scaffold(
      appBar: AppBar(title: const Text('Revise today')),
      body: Readable(child: _set.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Nothing to revise today. Well done!', textAlign: TextAlign.center),
              ),
            )
          : QuizRunner(
              questions: _set,
              onAnswered: (q, correct, _) async {
                await progress.recordReview(q, correct: correct);
                if (correct && context.mounted) {
                  await context.read<RewardsService>().addStars(RewardsService.starPerCheck);
                }
              },
              onFinished: () => Navigator.of(context).pop(),
              finishedNote: 'The ones you missed will come back tomorrow. The ones you got right come back after a longer gap.',
            )),
    );
  }
}
