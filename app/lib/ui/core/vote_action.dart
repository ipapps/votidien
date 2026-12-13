import 'package:flutter/material.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/ceremony_parts.dart';
import 'package:votidien/ui/core/figure_line.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/theme.dart';

/// On the blue panel while a round is open: what the voter has to do, or has
/// done. The app and the website show the same.
class VoteAction extends StatelessWidget {
  const VoteAction({
    required this.open,
    required this.myDay,
    required this.onVote,
    super.key,
  });

  final OpenRound open;

  /// Null when nobody is signed in.
  final MyDay? myDay;
  final VoidCallback onVote;

  @override
  Widget build(BuildContext context) {
    final myDay = this.myDay;
    if (myDay == null || !myDay.isDone(open.round)) {
      return BaroButton(
        label: 'Voter au ${roundText(open.round)}',
        live: true,
        onPressed: onVote,
      );
    }
    if (myDay.hasVoted(open.round)) {
      return FigureLine(
        spacing: 20,
        children: [
          const CeremonyStamp(size: 36),
          Text(
            'Résultats à ${hourText(open.closesAt)}',
            style: bodyStyle(15, color: baroWhite),
          ),
        ],
      );
    }
    return _Renewed(round: open.round, onVote: onVote);
  }
}

/// A running renewal will vote at the closing: nothing is left to do, but the
/// ballot stays one tap away.
class _Renewed extends StatelessWidget {
  const _Renewed({required this.round, required this.onVote});

  final int round;
  final VoidCallback onVote;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            "Vote d'hier reconduit",
            style: displayStyle(28, color: baroWhite),
          ),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: baroWhite,
            padding: EdgeInsets.zero,
            minimumSize: const Size(48, 48),
            alignment: Alignment.centerLeft,
            textStyle: bodyStyle(
              17,
              weight: FontWeight.w700,
            ).copyWith(decoration: TextDecoration.underline),
          ),
          onPressed: onVote,
          child: Text('Ou revoter pour le ${roundText(round)}'),
        ),
      ],
    );
  }
}
