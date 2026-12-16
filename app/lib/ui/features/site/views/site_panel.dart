import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/countdown.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/pills.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/core/vote_action.dart';
import 'package:votidien/ui/core/web_closed_view.dart';
import 'package:votidien/ui/features/site/bloc/site_bloc.dart';

/// The name of the site, then the state of the day, as on the home screen of
/// the app. Only the voting page adds what the visitor has to do.
class SitePanel extends StatelessWidget {
  const SitePanel({required this.state, super.key});

  final SiteLoaded state;

  @override
  Widget build(BuildContext context) {
    final today = state.today;
    final open = today.openRound;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Votidien', style: displayStyle(36, color: baroWhite)),
        Text(
          'Le baromètre quotidien de la présidentielle',
          style: bodyStyle(15, color: baroWhite),
        ),
        const SizedBox(height: 24),
        if (open == null)
          _ClosedVote(today: today)
        else
          _OpenVote(state: state, open: open),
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
    final (pill, message) = switch (today.status) {
      AppStatus.silence => (
        'Silence',
        "Autour de chaque tour de l'élection, le vote est coupé et les "
            'résultats ne sont pas affichés.',
      ),
      AppStatus.paused => (
        'Vote suspendu',
        'Le vote reprendra dès que possible.',
      ),
      AppStatus.finished => (
        'Baromètre terminé',
        "L'élection est passée. Merci d'avoir voté.",
      ),
      _ when _dayIsOver => (
        'Vote fermé',
        'Prochain vote demain à ${hourText(today.hours.opens)}.',
      ),
      _ => ('Vote fermé', 'Ouverture à ${hourText(today.hours.opens)}.'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StatusPill(label: pill),
        const SizedBox(height: 16),
        Text(message, style: bodyStyle(17, color: baroWhite)),
      ],
    );
  }
}

class _OpenVote extends StatelessWidget {
  const _OpenVote({required this.state, required this.open});

  final SiteLoaded state;
  final OpenRound open;

  @override
  Widget build(BuildContext context) {
    final deadline = state.deadline;
    final voters = state.live?.voters ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StatusPill(label: '${roundText(open.round)} en cours', live: true),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      thousandsText(voters),
                      style: displayStyle(54, color: baroWhite),
                    ),
                  ),
                  Text(
                    voters > 1 ? 'votants' : 'votant',
                    style: bodyStyle(15, color: baroWhite),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: deadline == null
                  ? const SizedBox.shrink()
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.bottomRight,
                      child: TimeLeft(
                        deadline: deadline,
                        style: displayStyle(28, color: baroWhite, height: 1.2),
                        captionStyle: bodyStyle(15, color: baroWhite),
                      ),
                    ),
            ),
          ],
        ),
        if (state.voting != SiteVoting.none) ...[
          const SizedBox(height: 24),
          if (state.voting == SiteVoting.closed)
            const _ClosedOnWeb()
          else
            VoteAction(
              open: open,
              myDay: state.myDay,
              onVote: () {
                context.read<SiteBloc>().add(const SiteBallotOpened());
                unawaited(context.push('/vote'));
              },
            ),
        ],
      ],
    );
  }
}

/// The round is open, but not from a browser.
class _ClosedOnWeb extends StatelessWidget {
  const _ClosedOnWeb();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 16,
      children: [
        Text(webClosedText, style: bodyStyle(15, color: baroWhite)),
        const BaroButton(
          label: "Voter dans l'application",
          inverted: true,
          onPressed: openStores,
        ),
      ],
    );
  }
}
