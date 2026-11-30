import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/use_cases/share_series.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/share_chart.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/history/bloc/history_bloc.dart';

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => HistoryBloc(
        resultsRepository: context.read<ResultsRepository>(),
        candidateRepository: context.read<CandidateRepository>(),
      )..add(const HistoryRequested()),
      child: const HistoryView(),
    );
  }
}

class HistoryView extends StatelessWidget {
  const HistoryView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const TitlePanel(
            title: 'Historique',
            subtitle: 'Le 1er tour de chaque jour',
            canGoBack: false,
          ),
          Expanded(
            child: BlocBuilder<HistoryBloc, HistoryState>(
              builder: (context, state) => switch (state) {
                HistoryLoading() => const LoadingView(),
                HistoryFailure() => UnavailableView(
                  onRetry: () => context.read<HistoryBloc>().add(
                    const HistoryRequested(),
                  ),
                ),
                HistoryLoaded(:final days) when days.isEmpty =>
                  const MessageView(
                    title: 'Pas encore de résultats',
                    message: 'Le premier tour clos apparaîtra ici.',
                  ),
                HistoryLoaded(:final days, :final candidates) => _Days(
                  days: days,
                  candidates: candidates,
                ),
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Days extends StatelessWidget {
  const _Days({required this.days, required this.candidates});

  final List<DayResult> days;
  final Map<String, Candidate> candidates;

  @override
  Widget build(BuildContext context) {
    final lines = chartLinesOf(historySeries(days), candidates);
    return PageColumn(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          ShareChart(
            lines: lines,
            labels: [for (final day in days) shortDayText(day.day)],
          ),
          const SizedBox(height: 12),
          ChartLegend(lines: lines),
          const SizedBox(height: 20),
          const SectionTitle('Le vainqueur de chaque soir, au 2nd tour'),
          for (final day in days.reversed)
            _DayRow(day: day, winner: candidates[day.winnerId]),
        ],
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({required this.day, required this.winner});

  final DayResult day;
  final Candidate? winner;

  @override
  Widget build(BuildContext context) {
    final place = day.roundNumber(2)?.ranking.firstOrNull;
    return InkWell(
      onTap: () => context.push('/resultats/${day.day}'),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: baroLine)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      longDayText(day.day),
                      style: bodyStyle(15, color: baroMuted),
                    ),
                    Text(
                      winner?.name ?? 'Pas encore de vainqueur',
                      style: bodyStyle(
                        17,
                        weight: FontWeight.w700,
                        color: baroBlue,
                      ),
                    ),
                  ],
                ),
              ),
              if (place != null)
                Text(
                  percentText(place.shareTenths),
                  style: displayStyle(22, color: baroBlue),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
