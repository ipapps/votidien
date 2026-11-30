import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/share_result.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/results/bloc/results_bloc.dart';
import 'package:votidien/ui/features/results/views/round_sections.dart';
import 'package:votidien/ui/features/results/views/winner_panel.dart';

class ResultsPage extends StatelessWidget {
  const ResultsPage({required this.day, super.key});

  final String day;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => ResultsBloc(
        resultsRepository: context.read<ResultsRepository>(),
        candidateRepository: context.read<CandidateRepository>(),
      )..add(ResultsRequested(day)),
      child: ResultsView(day: day),
    );
  }
}

class ResultsView extends StatelessWidget {
  const ResultsView({
    required this.day,
    this.send = sendToShareSheet,
    super.key,
  });

  final String day;
  final ShareSender send;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BlocBuilder<ResultsBloc, ResultsState>(
        builder: (context, state) => switch (state) {
          ResultsLoading() => const LoadingView(),
          ResultsFailure() => UnavailableView(
            onRetry: () =>
                context.read<ResultsBloc>().add(ResultsRequested(day)),
          ),
          ResultsLoaded(:final result, :final candidates) => _Day(
            result: result,
            candidates: candidates,
            send: send,
          ),
        },
      ),
    );
  }
}

/// A stateful widget only to keep the key of the shared image.
class _Day extends StatefulWidget {
  const _Day({
    required this.result,
    required this.candidates,
    required this.send,
  });

  final DayResult result;
  final Map<String, Candidate> candidates;
  final ShareSender send;

  @override
  State<_Day> createState() => _DayState();
}

class _DayState extends State<_Day> {
  final GlobalKey _imageKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final candidates = widget.candidates;
    final first = result.roundNumber(1);
    final second = result.roundNumber(2);
    final winner = candidates[result.winnerId];
    final winnerPlace = second?.ranking.firstOrNull;
    final hasWinner = winner != null && winnerPlace != null;
    return StatusBarShield(
      child: PageColumn(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            if (hasWinner)
              RepaintBoundary(
                key: _imageKey,
                child: WinnerPanel(
                  day: result.day,
                  winner: winner,
                  place: winnerPlace,
                ),
              )
            else
              TitlePanel(title: 'Résultats', subtitle: longDayText(result.day)),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 24,
                children: [
                  if (hasWinner)
                    ShareButton(
                      boundaryKey: _imageKey,
                      send: widget.send,
                      text:
                          '${winner.title} du jour : ${winner.name}, '
                          '${percentText(winnerPlace.shareTenths)}.',
                    ),
                  if (second != null)
                    RoundSection(round: second, candidates: candidates),
                  if (first != null)
                    RoundSection(round: first, candidates: candidates),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
