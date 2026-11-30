import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/ceremony_parts.dart';
import 'package:votidien/ui/core/countdown.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/home/bloc/home_bloc.dart';

/// White at 13 %: present, without hiding the figures over it.
const _watermarkInk = Color(0x21FFFFFF);

/// The panel while a round is open: the participation, the time left, and
/// what the voter has to do, or has done.
class OpenVote extends StatelessWidget {
  const OpenVote({required this.state, required this.open, super.key});

  final HomeLoaded state;
  final OpenRound open;

  /// Back from the ballot, the home shows again and its ResumeListener
  /// refreshes it, so the vote just cast is counted at once.
  void _vote(BuildContext context) {
    unawaited(context.push('/vote'));
  }

  @override
  Widget build(BuildContext context) {
    final deadline = state.deadline;
    final myDay = state.myDay;
    final hasVoted = myDay != null && myDay.hasVoted(open.round);
    // The duel only renews a candidate who is in it, which the app does not
    // know, so the second round keeps its button.
    final renewed = myDay != null && myDay.renewing && open.round == 1;
    final voters = state.live?.voters ?? 0;
    final figure = displayStyle(28, color: baroWhite);
    final caption = bodyStyle(15, color: baroWhite);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          spacing: 12,
          children: [
            Flexible(
              child: _Line(
                children: [
                  Text(thousandsText(voters), style: figure),
                  Text(voters > 1 ? 'votants' : 'votant', style: caption),
                ],
              ),
            ),
            if (deadline != null)
              Flexible(
                flex: 2,
                child: _Line(
                  alignment: Alignment.centerRight,
                  children: [
                    Text('Fin dans', style: caption),
                    Countdown(deadline: deadline, style: figure),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        if (hasVoted)
          _Line(
            spacing: 20,
            children: [
              const CeremonyStamp(size: 36),
              Text('Résultats à ${hourText(open.closesAt)}', style: caption),
            ],
          )
        else if (renewed)
          _Renewed(round: open.round, onVote: () => _vote(context))
        else
          BaroButton(
            label: 'Voter au ${roundText(open.round)}',
            live: true,
            onPressed: () => _vote(context),
          ),
      ],
    );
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

/// « A voté » across the whole panel, very pale, once the vote is in. The
/// stamp beside the results already says it to a screen reader.
class VotedWatermark extends StatelessWidget {
  const VotedWatermark({super.key});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Transform.rotate(
          angle: -0.17,
          child: FittedBox(
            child: Text(
              'A voté',
              style: displayStyle(84, color: _watermarkInk),
            ),
          ),
        ),
      ),
    );
  }
}

/// A figure and its words on one baseline, shrunk rather than cut on a small
/// screen.
class _Line extends StatelessWidget {
  const _Line({
    required this.children,
    this.alignment = Alignment.centerLeft,
    this.spacing = 8,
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
