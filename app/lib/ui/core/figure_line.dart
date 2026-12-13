import 'package:flutter/material.dart';

/// A figure and its words on one baseline, shrunk rather than cut on a small
/// screen.
class FigureLine extends StatelessWidget {
  const FigureLine({
    required this.children,
    this.alignment = Alignment.centerLeft,
    this.spacing = 8,
    super.key,
  });

  final List<Widget> children;
  final Alignment alignment;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: spacing,
        children: children,
      ),
    );
  }
}
