import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../layout.dart';
import '../services/achievements.dart';
import '../services/rewards_service.dart';

/// The student's level, today's goal and every badge, earned or still to win.
/// Students only compare with their own past selves: there is no leaderboard.
class BadgesScreen extends StatelessWidget {
  const BadgesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final r = context.watch<RewardsService>();
    final level = r.level;
    final next = Level.after(level);
    final earned = r.badges;
    final today = r.starsToday;
    return Scaffold(
      appBar: AppBar(title: const Text('My stars and badges')),
      body: Readable(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          LevelCard(stars: r.stars),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: DailyGoalRing(today: today, goal: RewardsService.dailyGoal, size: 44),
              title: Text(today >= RewardsService.dailyGoal ? 'Daily goal reached!' : 'Today\'s goal'),
              subtitle: Text('$today of ${RewardsService.dailyGoal} stars today. '
                  '${r.streak > 0 ? '${r.streak}-day streak.' : 'Study today to start a streak.'}'),
            ),
          ),
          const SizedBox(height: 12),
          Text('Badges: ${earned.length} of ${Award.all.length}', style: t.textTheme.titleMedium),
          const SizedBox(height: 8),
          LayoutBuilder(builder: (context, box) {
            final cols = (box.maxWidth / 170).floor().clamp(2, 5);
            return GridView.count(
              crossAxisCount: cols,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.95,
              children: [for (final b in Award.all) _BadgeTile(badge: b, earned: earned.containsKey(b.id))],
            );
          }),
          const SizedBox(height: 16),
          Text('How to earn stars', style: t.textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text('• Got it on a note card: 1 star for each new idea\n'
              '• Listen to a chapter\'s notes: 2 stars\n'
              '• Quick win: 1 star per right answer, 2 more for all 3 (once a day per chapter)\n'
              '• Right answer in Practice: 1 star\n'
              '• Finish a class: 5 stars'),
          if (next != null) ...[
            const SizedBox(height: 12),
            Text('Next level: ${next.name} at ${next.from} stars.', style: t.textTheme.bodySmall),
          ],
          const SizedBox(height: 8),
          Text('Stars and badges stay on this device. They are only for you: there is nothing to buy and no '
              'ranking against other children.', style: t.textTheme.bodySmall),
        ]),
      ),
    );
  }
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({required this.badge, required this.earned});
  final Award badge;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    return Card(
      color: earned ? const Color(0xFFFFF3C4) : cs.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: earned ? const Color(0xFFFFB300) : cs.outlineVariant,
            child: Icon(earned ? badge.icon : Icons.lock_outline, color: Colors.white, size: 28),
          ),
          const SizedBox(height: 8),
          Text(badge.title,
              textAlign: TextAlign.center,
              style: t.textTheme.labelLarge?.copyWith(color: earned ? const Color(0xFF5D4037) : null)),
          const SizedBox(height: 2),
          Text(badge.how,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.bodySmall?.copyWith(color: earned ? const Color(0xFF6D4C41) : null)),
        ]),
      ),
    );
  }
}

/// The level, its name and how far it is to the next one.
class LevelCard extends StatelessWidget {
  const LevelCard({super.key, required this.stars, this.compact = false});
  final int stars;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final level = Level.of(stars);
    final next = Level.after(level);
    final p = next == null ? 1.0 : (stars - level.from) / (next.from - level.from);
    final bar = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text('Level ${level.number}: ${level.name}', style: compact ? t.textTheme.labelLarge : t.textTheme.titleMedium),
        const Spacer(),
        const Icon(Icons.star_rounded, color: Colors.amber, size: 18),
        Text(' $stars'),
      ]),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(value: p.clamp(0.0, 1.0), minHeight: compact ? 6 : 10),
      ),
      const SizedBox(height: 4),
      Text(next == null ? 'Top level reached!' : '${next.from - stars} more stars to ${next.name}',
          style: t.textTheme.bodySmall),
    ]);
    if (compact) return bar;
    return Card(child: Padding(padding: const EdgeInsets.all(16), child: bar));
  }
}

/// A ring that fills as the day's stars add up to the goal.
class DailyGoalRing extends StatelessWidget {
  const DailyGoalRing({super.key, required this.today, required this.goal, this.size = 36});
  final int today;
  final int goal;
  final double size;

  @override
  Widget build(BuildContext context) {
    final done = today >= goal;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox(
          width: size,
          height: size,
          child: CircularProgressIndicator(
            value: (today / goal).clamp(0.0, 1.0),
            strokeWidth: size / 9,
            color: done ? Colors.green : Colors.amber,
            backgroundColor: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        Icon(done ? Icons.check : Icons.flag, size: size * 0.45, color: done ? Colors.green : Colors.amber),
      ]),
    );
  }
}
