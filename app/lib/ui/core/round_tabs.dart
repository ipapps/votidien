import 'package:flutter/material.dart';
import 'package:votidien/ui/core/baro_chip.dart';
import 'package:votidien/ui/core/french_format.dart';

/// Two tabs, [initialRound] shown first. Which one is open is purely visual
/// state, so it stays in this widget and out of the Blocs. When the round to
/// show first changes, at 20h for instance, the tabs follow it. [trailing]
/// sits at the right end of the tabs, and [firstTrailing] there too, but only
/// while the first round shows.
class RoundTabs extends StatefulWidget {
  const RoundTabs({
    required this.first,
    required this.second,
    this.initialRound = 1,
    this.trailing,
    this.firstTrailing,
    super.key,
  });

  final Widget first;
  final Widget second;
  final int initialRound;
  final Widget? trailing;
  final Widget? firstTrailing;

  @override
  State<RoundTabs> createState() => _RoundTabsState();
}

class _RoundTabsState extends State<RoundTabs> {
  late int _round = widget.initialRound;

  @override
  void didUpdateWidget(RoundTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialRound != widget.initialRound) {
      _round = widget.initialRound;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            // A line too wide for a large text scrolls, and runs to the edge
            // of the screen as it does.
            clipBehavior: Clip.none,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: IntrinsicWidth(
                child: Row(
                  spacing: 8,
                  children: [
                    for (final round in const [1, 2])
                      BaroChip(
                        label: roundText(round),
                        selected: round == _round,
                        onTap: () => setState(() => _round = round),
                      ),
                    if (widget.trailing ??
                            (_round == 1 ? widget.firstTrailing : null)
                        case final trailing?) ...[
                      const Spacer(),
                      trailing,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (_round == 1) widget.first else widget.second,
      ],
    );
  }
}
