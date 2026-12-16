import 'dart:async';

import 'package:flutter/material.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/theme.dart';

/// The switch above the button of the ballot: the same vote for seven days. The
/// "i" tells how that works.
class RenewalChoice extends StatelessWidget {
  const RenewalChoice({
    required this.renew,
    required this.onChanged,
    required this.keeps,
    super.key,
  });

  final bool renew;

  /// In the duel, a running renewal keeps its candidate: the switch keeps it
  /// or stops it.
  final bool keeps;

  String get _label =>
      keeps ? 'Garder ma reconduction' : 'Reconduire pendant 7 jours';

  /// Null while the vote leaves: the switch no longer moves.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: ExcludeSemantics(
                  child: GestureDetector(
                    onTap: switch (onChanged) {
                      final onChanged? => () => onChanged(!renew),
                      null => null,
                    },
                    child: Text(
                      _label,
                      style: bodyStyle(
                        16,
                        weight: FontWeight.w700,
                        color: baroBlue,
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Comment marche la reconduction',
                icon: const Icon(Icons.info_outline, color: baroBlue, size: 24),
                onPressed: () => unawaited(
                  showDialog<void>(
                    context: context,
                    builder: (context) => const _Explanation(),
                  ),
                ),
              ),
            ],
          ),
        ),
        Semantics(
          label: _label,
          child: Switch(
            padding: EdgeInsets.zero,
            activeTrackColor: baroRed,
            trackOutlineColor: WidgetStateProperty.resolveWith(
              (states) =>
                  states.contains(WidgetState.selected) ? baroRed : baroLine,
            ),
            value: renew,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _Explanation extends StatelessWidget {
  const _Explanation();

  static const _everyDay =
      'Les jours où vous ne votez pas, votre vote est compté à la fin du '
      'tour, pendant 7\u{00A0}jours.';
  static const _change =
      'Vous pouvez changer de vote chaque jour. Un nouveau vote reconduit '
      'relance les 7\u{00A0}jours.';
  static const _duel = 'Au 2nd tour, il compte si votre candidat est qualifié.';
  static const _kept =
      'Au 2nd tour, une reconduction en cours garde son candidat : voter la '
      'prolonge de 7\u{00A0}jours.';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Vote reconduit', style: displayStyle(28, color: baroBlue)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            for (final line in const [_everyDay, _change, _duel, _kept])
              Text(line, style: bodyStyle(16, color: baroBlue)),
          ],
        ),
      ),
      actions: [
        BaroButton(
          label: "J'ai compris",
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
