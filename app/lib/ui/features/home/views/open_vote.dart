import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/countdown.dart';
import 'package:votidien/ui/core/figure_line.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/core/vote_action.dart';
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
    context.read<HomeBloc>().add(const HomeBallotOpened());
    unawaited(context.push('/vote'));
  }

  @override
  Widget build(BuildContext context) {
    final deadline = state.deadline;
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
              child: FigureLine(
                children: [
                  Text(thousandsText(voters), style: figure),
                  Text(voters > 1 ? 'votants' : 'votant', style: caption),
                ],
              ),
            ),
            if (deadline != null)
              Flexible(
                flex: 2,
                child: FigureLine(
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
        VoteAction(
          open: open,
          myDay: state.myDay,
          onVote: () => _vote(context),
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
