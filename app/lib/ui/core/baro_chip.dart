import 'package:flutter/material.dart';
import 'package:votidien/ui/core/theme.dart';

/// A choice among a few: filled blue when chosen, outlined otherwise.
class BaroChip extends StatelessWidget {
  const BaroChip({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? baroBlue : baroWhite,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? baroBlue : baroLine, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Text(
              label,
              style: bodyStyle(
                15,
                weight: FontWeight.w700,
                color: selected ? baroWhite : baroBlue,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
