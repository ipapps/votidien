import 'package:flutter/material.dart';
import 'package:votidien/ui/core/theme.dart';

/// From this width on, the blue panel and the results stand side by side.
const sideBySideFrom = 900.0;

const _panelWidth = 400.0;
const _gap = 48.0;
const _margin = 32.0;

/// The blue panel on the left, the results on the right: the website on a
/// wide screen, and the home screen on a tablet.
class SideBySide extends StatelessWidget {
  const SideBySide({required this.panel, required this.results, super.key});

  final Widget panel;

  /// None while there is no result to show.
  final Widget? results;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(_margin),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: _panelWidth + _gap + pageMaxWidth,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _panelWidth,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(32),
                    child: panel,
                  ),
                ),
                const SizedBox(width: _gap),
                Expanded(child: results ?? const SizedBox.shrink()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
