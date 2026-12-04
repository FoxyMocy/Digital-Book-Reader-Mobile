import 'dart:ui' show DisplayFeatureType;

import 'package:flutter/widgets.dart';

/// Material 3 window size classes (by available width).
enum WindowSize { compact, medium, expanded }

WindowSize windowSizeOf(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  if (width < 600) return WindowSize.compact;
  if (width < 840) return WindowSize.medium;
  return WindowSize.expanded;
}

/// True on a book-style foldable (open, or half-open with the fold running top to bottom).
bool hasVerticalHinge(BuildContext context) => MediaQuery.displayFeaturesOf(context).any(
      (f) =>
          (f.type == DisplayFeatureType.hinge || f.type == DisplayFeatureType.fold) &&
          f.bounds.height > f.bounds.width,
    );

/// Keeps forms and lists at a readable width on tablets and unfolded phones.
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.maxWidth = 840});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child),
      );
}
