import 'package:material_ui/material_ui.dart';

/// A level, earned by total stars. Levels only cheer the student on; there is
/// no leaderboard and nothing to buy.
class Level {
  const Level(this.number, this.name, this.from);
  final int number;
  final String name;

  /// Stars needed to reach this level.
  final int from;

  static const all = [
    Level(1, 'Beginner', 0),
    Level(2, 'Explorer', 10),
    Level(3, 'Learner', 30),
    Level(4, 'Thinker', 60),
    Level(5, 'Problem solver', 100),
    Level(6, 'Scholar', 160),
    Level(7, 'Star student', 240),
    Level(8, 'Champion', 350),
    Level(9, 'Master', 500),
    Level(10, 'Grand master', 700),
    Level(11, 'Legend', 1000),
  ];

  static Level of(int stars) => all.lastWhere((l) => stars >= l.from);

  /// The next level, or null at the top.
  static Level? after(Level l) => l.number < all.length ? all[l.number] : null;
}

/// What a badge looks at to decide whether it is earned.
class BadgeFacts {
  const BadgeFacts({
    required this.stars,
    required this.streak,
    required this.classes,
    required this.chaptersAllIdeas,
    required this.perfectQuickWins,
    required this.listened,
    required this.dailyGoalDays,
    required this.cardsSeen,
    this.bossWins = 0,
    this.flawlessBosses = 0,
  });
  final int stars;
  final int streak;
  final int classes;

  /// Chapters where every key idea is learned (a full mind map).
  final int chaptersAllIdeas;
  final int perfectQuickWins;
  final int listened;
  final int dailyGoalDays;
  final int cardsSeen;

  /// Chapters whose boss battle was won, and won with every heart left.
  final int bossWins;
  final int flawlessBosses;
}

class Award {
  const Award(this.id, this.title, this.how, this.icon, this.test);
  final String id;
  final String title;

  /// How to earn it, shown on the badges screen.
  final String how;
  final IconData icon;
  final bool Function(BadgeFacts f) test;

  static final all = <Award>[
    Award('first_star', 'First star', 'Earn your first star.', Icons.star, (f) => f.stars >= 1),
    Award('card_flipper', 'Card flipper', 'Go through 10 note cards.', Icons.style, (f) => f.cardsSeen >= 10),
    Award('good_listener', 'Good listener', 'Listen to your teacher read a chapter\'s notes.', Icons.headphones,
        (f) => f.listened >= 1),
    Award('idea_collector', 'Idea collector', 'Learn every key idea in a chapter.', Icons.hub, (f) => f.chaptersAllIdeas >= 1),
    Award('map_maker', 'Map maker', 'Fill in the mind maps of 3 chapters.', Icons.account_tree,
        (f) => f.chaptersAllIdeas >= 3),
    Award('quick_win', 'Perfect quick win', 'Get all 3 right in a quick win.', Icons.bolt, (f) => f.perfectQuickWins >= 1),
    Award('first_class', 'First class', 'Finish a class with your teacher.', Icons.co_present, (f) => f.classes >= 1),
    Award('goal_getter', 'Goal getter', 'Reach your daily goal.', Icons.flag, (f) => f.dailyGoalDays >= 1),
    Award('streak_3', '3-day streak', 'Learn something 3 days in a row.', Icons.local_fire_department,
        (f) => f.streak >= 3),
    Award('streak_7', 'Week of learning', 'Learn something 7 days in a row.', Icons.whatshot, (f) => f.streak >= 7),
    Award('stars_50', '50 stars', 'Collect 50 stars.', Icons.auto_awesome, (f) => f.stars >= 50),
    Award('stars_200', '200 stars', 'Collect 200 stars.', Icons.military_tech, (f) => f.stars >= 200),
    Award('boss_1', 'Boss beaten', 'Win a chapter\'s boss battle.', Icons.shield, (f) => f.bossWins >= 1),
    Award('boss_flawless', 'Flawless victory', 'Win a boss battle without losing a heart.', Icons.diamond,
        (f) => f.flawlessBosses >= 1),
    Award('boss_10', 'Boss hunter', 'Win the boss battles of 10 chapters.', Icons.castle, (f) => f.bossWins >= 10),
    Award('boss_50', 'World conqueror', 'Win the boss battles of 50 chapters.', Icons.public, (f) => f.bossWins >= 50),
    Award('streak_30', 'Month of learning', 'Learn something 30 days in a row.', Icons.emoji_events,
        (f) => f.streak >= 30),
  ];

  static Award? byId(String id) {
    for (final b in all) {
      if (b.id == id) return b;
    }
    return null;
  }
}

/// Something to celebrate: a new badge or a new level.
class Celebration {
  const Celebration({required this.title, required this.message, required this.icon});
  final String title;
  final String message;
  final IconData icon;
}
