import 'package:material_ui/material_ui.dart';

/// Screen sizes, following Material's window size classes:
/// phones are under 600 wide, tablets in portrait 600 to 839, and tablets in
/// landscape (or large tablets) 840 and wider.
class Layout {
  static const medium = 600.0;
  static const expanded = 840.0;

  /// Wide enough to put the AI teacher beside the chapter.
  static const twoPane = 1000.0;

  /// Comfortable reading width for text and cards on a big screen.
  static const readable = 760.0;

  static double width(BuildContext context) => MediaQuery.sizeOf(context).width;
  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).shortestSide >= medium;
}

/// Keeps text and cards to a comfortable width on tablets. On phones the
/// screen is narrower than [maxWidth], so nothing changes.
class Readable extends StatelessWidget {
  const Readable({
    super.key,
    required this.child,
    this.maxWidth = Layout.readable,
  });
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      // Keep the child's constraints tight, as they were before, only narrower.
      if (c.maxWidth <= maxWidth) return child;
      return Center(
        child: SizedBox(
          width: maxWidth,
          height: c.hasBoundedHeight ? c.maxHeight : null,
          child: child,
        ),
      );
    },
  );
}
