import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/countdown.dart';
import 'package:votidien/ui/core/day_strip.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/home/bloc/home_bloc.dart';

/// The rounds of the day on the strip. Between the two real rounds, the duel
/// is the only round, from the opening to its closing.
List<DaySegment> daySegments(Today today) {
  final hours = today.hours;
  final open = today.openRound?.round;
  final closure = today.lastClosure;
  final closedToday = closure != null && closure.day == today.day
      ? closure.round
      : 0;
  RoundStep step(int round) {
    if (open == null) {
      return round <= closedToday ? RoundStep.done : RoundStep.coming;
    }
    if (round < open) return RoundStep.done;
    return round == open ? RoundStep.live : RoundStep.coming;
  }

  return [
    if (!today.duelOnly)
      DaySegment(
        round: 1,
        opens: hours.opens,
        closes: hours.firstCloses,
        step: step(1),
      ),
    DaySegment(
      round: 2,
      opens: today.duelOnly ? hours.opens : hours.firstCloses,
      closes: hours.secondCloses,
      step: step(2),
    ),
  ];
}

/// The top of the home screen: today, where the day stands, and the way to
/// vote.
class LivePanel extends StatelessWidget {
  const LivePanel({required this.state, super.key});

  final HomeLoaded state;

  @override
  Widget build(BuildContext context) {
    final today = state.today;
    final open = today.openRound;
    final withStrip =
        today.status != AppStatus.paused && today.status != AppStatus.finished;
    return BluePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(day: today.day),
          const SizedBox(height: 16),
          if (withStrip) ...[
            DayStrip(segments: daySegments(today), deadline: state.deadline),
            const SizedBox(height: 20),
          ],
          if (open == null || !withStrip)
            _ClosedVote(today: today)
          else if (state.closing)
            _Closing(round: open.round)
          else
            _OpenVote(state: state, open: open),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.day});

  final String day;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(
            "Aujourd'hui",
            style: displayStyle(36, color: baroWhite),
          ),
        ),
        Text(longDayText(day), style: bodyStyle(15, color: baroWhite)),
      ],
    );
  }
}

/// The few seconds between a closing and its results: the vote is over, the
/// count is under way, and the home looks again on its own.
class _Closing extends StatelessWidget {
  const _Closing({required this.round});

  final int round;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${roundText(round)} terminé',
          style: bodyStyle(15, weight: FontWeight.w700, color: baroWhite),
        ),
        const SizedBox(height: 8),
        Row(
          spacing: 12,
          children: [
            const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: baroWhite,
              ),
            ),
            Flexible(
              child: Text(
                'Calcul en cours…',
                style: displayStyle(28, color: baroWhite),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Les résultats arrivent dans quelques secondes.',
          style: bodyStyle(15, color: baroWhite),
        ),
      ],
    );
  }
}

class _ClosedVote extends StatelessWidget {
  const _ClosedVote({required this.today});

  final Today today;

  bool get _dayIsOver {
    final closure = today.lastClosure;
    return closure != null && closure.day == today.day && closure.round == 2;
  }

  @override
  Widget build(BuildContext context) {
    final opens = hourText(today.hours.opens);
    final (title, message) = switch (today.status) {
      AppStatus.paused => (
        'Vote suspendu',
        'Le vote reprendra dès que possible.',
      ),
      AppStatus.finished => (
        'Baromètre terminé',
        "L'élection est passée. Merci d'avoir voté.",
      ),
      _ when _dayIsOver => ('Vote fermé', 'Prochain vote demain à $opens.'),
      _ => ('Vote fermé', 'Ouverture à $opens.'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: bodyStyle(17, weight: FontWeight.w700, color: baroWhite),
        ),
        Text(message, style: bodyStyle(17, color: baroWhite)),
      ],
    );
  }
}

class _OpenVote extends StatelessWidget {
  const _OpenVote({required this.state, required this.open});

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
            children: [
              Text('A voté', style: figure),
              Text(
                'Résultats à ${hourText(open.closesAt)}',
                style: caption,
              ),
            ],
          )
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

/// A figure and its words on one baseline, shrunk rather than cut on a small
/// screen.
class _Line extends StatelessWidget {
  const _Line({
    required this.children,
    this.alignment = Alignment.centerLeft,
  });

  final List<Widget> children;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: 8,
        children: children,
      ),
    );
  }
}
