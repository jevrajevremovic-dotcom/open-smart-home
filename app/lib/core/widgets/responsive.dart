import 'package:flutter/material.dart';

/// Width classes, aligned with Material 3 window size classes.
enum WindowSize {
  /// Phones in portrait.
  compact,

  /// Large phones in landscape, small tablets.
  medium,

  /// Tablets.
  expanded,

  /// Large tablets and wall panels.
  large;

  static WindowSize fromWidth(double width) {
    if (width < Breakpoints.medium) return compact;
    if (width < Breakpoints.expanded) return medium;
    if (width < Breakpoints.large) return expanded;
    return large;
  }

  static WindowSize of(BuildContext context) =>
      fromWidth(MediaQuery.sizeOf(context).width);

  /// Suggested number of grid columns for dashboard cards.
  int get gridColumns => switch (this) {
    compact => 1,
    medium => 2,
    expanded => 3,
    large => 4,
  };

  bool get usesNavigationRail => this != compact;
}

/// Text set to about 1.5× or more: side-by-side layouts stack, so words
/// wrap between, not inside.
bool largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) >= 15;

/// With [largeText] the segments stand under each other: a rounded box
/// instead of a pill, whose curve would cut the first and last, and each
/// tall enough for a finger.
ButtonStyle? segmentStyle(BuildContext context) => largeText(context)
    ? SegmentedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        minimumSize: const Size(48, 52),
      )
    : null;

/// The only place breakpoint values are defined.
abstract final class Breakpoints {
  static const double medium = 600;
  static const double expanded = 840;
  static const double large = 1200;

  /// Max width of single-column forms (onboarding, settings) on wide screens.
  static const double formMaxWidth = 560;
}

/// Centers [child] and limits its width; used for forms on tablets.
class ConstrainedContent extends StatelessWidget {
  const ConstrainedContent({
    super.key,
    required this.child,
    this.maxWidth = Breakpoints.formMaxWidth,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// Stat tiles: two equal columns on phones (an odd last tile takes the whole
/// row), natural widths on larger screens.
class TileWrap extends StatelessWidget {
  const TileWrap({super.key, required this.children, this.spacing = 12});

  final List<Widget> children;
  final double spacing;

  static const _minTile = 190.0;
  static const _maxTile = 260.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        // Tiles of one row are equally wide and high; on a phone two to a
        // row, and an odd last one takes the whole row.
        final compact = WindowSize.fromWidth(width) == WindowSize.compact;
        final perRow = compact
            ? (largeText(context) ? 1 : 2)
            : ((width + spacing) / (_minTile + spacing)).floor().clamp(
                1,
                children.length.clamp(1, 100),
              );
        final tile = compact
            ? (width - spacing * (perRow - 1)) / perRow
            : ((width - spacing * (perRow - 1)) / perRow).clamp(0.0, _maxTile);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: spacing,
          children: [
            for (var i = 0; i < children.length; i += perRow)
              if (compact && i == children.length - 1)
                SizedBox(width: width, child: children[i])
              else
                IntrinsicHeight(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: spacing,
                    children: [
                      for (final c in children.skip(i).take(perRow))
                        SizedBox(width: tile, child: c),
                    ],
                  ),
                ),
          ],
        );
      },
    );
  }
}
