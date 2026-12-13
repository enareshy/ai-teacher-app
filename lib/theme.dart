import 'package:material_ui/material_ui.dart';

const kPrimary = Color(0xFF0B4F6C);
const kAccent = Color(0xFFF29E4C);

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: kPrimary,
    brightness: brightness,
    primary: brightness == Brightness.light ? kPrimary : const Color(0xFF5FB3D6),
    secondary: kAccent,
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor:
        brightness == Brightness.light ? const Color(0xFFE8EEF2) : const Color(0xFF0B1418),
    cardTheme: const CardThemeData(
      elevation: 0,
      margin: EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
    ),
    appBarTheme: const AppBarTheme(centerTitle: false),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(14))),
    ),
  );
}

IconData subjectIcon(String subject) {
  final s = subject.toLowerCase();
  if (s.contains('math')) return Icons.calculate_outlined;
  if (s.contains('physics')) return Icons.bolt_outlined;
  if (s.contains('chem')) return Icons.science_outlined;
  if (s.contains('bio')) return Icons.eco_outlined;
  if (s.contains('science') && !s.contains('social') && !s.contains('political') && !s.contains('computer')) {
    return Icons.science_outlined;
  }
  if (s.contains('english')) return Icons.menu_book_outlined;
  if (s.contains('hindi') || s.contains('sanskrit') || s.contains('urdu')) return Icons.translate;
  if (s.contains('history')) return Icons.account_balance_outlined;
  if (s.contains('geography')) return Icons.public;
  if (s.contains('social') || s.contains('society')) return Icons.groups_outlined;
  if (s.contains('econom') || s.contains('account') || s.contains('business')) return Icons.trending_up;
  if (s.contains('computer') || s.contains('informat') || s.contains('ict')) return Icons.computer;
  if (s.contains('art')) return Icons.palette_outlined;
  if (s.contains('physical') || s.contains('health') || s.contains('khel') || s.contains('yoga')) {
    return Icons.sports_handball_outlined;
  }
  if (s.contains('environment') || s.contains('world')) return Icons.park_outlined;
  return Icons.auto_stories_outlined;
}
