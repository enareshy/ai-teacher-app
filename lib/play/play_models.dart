import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// A chapter taught as a game: a story, levels, and in each level a short
/// narrated video (scenes drawn in code) followed by a challenge to play.
/// Lessons live in `assets/play/<chapter id>.json`.
class PlayLesson {
  PlayLesson({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.story,
    required this.storyEmoji,
    required this.badgeEmoji,
    required this.badgeName,
    required this.levels,
    required this.colour,
  });

  final String id;
  final String title;
  final String subtitle;

  /// What the teacher says to open the adventure.
  final List<String> story;
  final String storyEmoji;
  final String badgeEmoji;
  final String badgeName;
  final List<PlayLevel> levels;

  /// ARGB colour for the stage background.
  final int colour;

  factory PlayLesson.fromJson(Map<String, dynamic> j) => PlayLesson(
        id: j['id'] as String,
        title: j['title'] as String,
        subtitle: j['subtitle'] as String? ?? '',
        story: _strings(j['story']),
        storyEmoji: j['storyEmoji'] as String? ?? '🎒',
        badgeEmoji: j['badge']?['emoji'] as String? ?? '🏅',
        badgeName: j['badge']?['name'] as String? ?? 'Chapter champion',
        colour: int.parse((j['colour'] as String? ?? 'FF0B4F6C'), radix: 16),
        levels: [for (final l in (j['levels'] as List)) PlayLevel.fromJson(l as Map<String, dynamic>)],
      );

  int get sceneCount => levels.fold(0, (a, l) => a + l.video.length);
}

class PlayLevel {
  PlayLevel({
    required this.id,
    required this.title,
    required this.emoji,
    required this.goal,
    required this.video,
    required this.game,
    required this.win,
    this.boss = false,
  });

  final String id;
  final String title;
  final String emoji;
  final String goal;
  final List<Scene> video;
  final Map<String, dynamic> game;

  /// What the teacher says when the level is won.
  final String win;
  final bool boss;

  String get gameType => game['type'] as String? ?? 'quiz';

  factory PlayLevel.fromJson(Map<String, dynamic> j) => PlayLevel(
        id: j['id'] as String,
        title: j['title'] as String,
        emoji: j['emoji'] as String? ?? '⭐',
        goal: j['goal'] as String? ?? '',
        video: [for (final s in (j['video'] as List? ?? const [])) Scene.fromJson(s as Map<String, dynamic>)],
        game: (j['game'] as Map).cast<String, dynamic>(),
        win: j['win'] as String? ?? 'Well done!',
        boss: j['boss'] as bool? ?? false,
      );
}

/// One scene of a lesson video: lines the teacher speaks and a picture that
/// builds up while she speaks.
class Scene {
  Scene({required this.title, required this.say, required this.visual, this.tag = ''});
  final String title;
  final List<String> say;
  final Map<String, dynamic> visual;

  /// A small label such as "Real world", "Compare" or "Example".
  final String tag;

  String get visualType => visual['type'] as String? ?? 'hero';

  factory Scene.fromJson(Map<String, dynamic> j) => Scene(
        title: j['title'] as String? ?? '',
        say: _strings(j['say']),
        visual: (j['visual'] as Map? ?? const {'type': 'hero'}).cast<String, dynamic>(),
        tag: j['tag'] as String? ?? '',
      );
}

List<String> _strings(Object? v) => [for (final x in (v as List? ?? const [])) '$x'];

/// The chapters that have a play lesson, and loading them.
class PlayLibrary {
  /// Kept in code so screens know at once whether a chapter has a lesson.
  static const ids = <String>{'10-jemh1-1', '10-jesc1-1', '10-jess2-1'};

  static bool has(String chapterId) => ids.contains(chapterId);

  static final _cache = <String, PlayLesson>{};

  static Future<PlayLesson> load(String chapterId) async {
    final hit = _cache[chapterId];
    if (hit != null) return hit;
    final raw = await rootBundle.loadString('assets/play/$chapterId.json');
    return _cache[chapterId] = PlayLesson.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }
}
