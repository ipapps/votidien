import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/resume_listener.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/trends/bloc/trends_bloc.dart';
import 'package:votidien/ui/features/trends/views/momentum_section.dart';
import 'package:votidien/ui/features/trends/views/movement_section.dart';
import 'package:votidien/ui/features/trends/views/record_section.dart';

class TrendsPage extends StatelessWidget {
  const TrendsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => TrendsBloc(
        resultsRepository: context.read<ResultsRepository>(),
        candidateRepository: context.read<CandidateRepository>(),
      )..add(const TrendsRequested()),
      child: const TrendsView(),
    );
  }
}

class TrendsView extends StatelessWidget {
  const TrendsView({super.key});

  @override
  Widget build(BuildContext context) {
    return ResumeListener(
      onResume: () => context.read<TrendsBloc>().add(const TrendsRequested()),
      child: Scaffold(
        body: Column(
          children: [
            const TitlePanel(title: 'Tendances', canGoBack: false),
            Expanded(
              child: BlocBuilder<TrendsBloc, TrendsState>(
                builder: (context, state) => switch (state) {
                  TrendsLoading() => const LoadingView(),
                  TrendsFailure() => UnavailableView(
                    onRetry: () => context.read<TrendsBloc>().add(
                      const TrendsRequested(),
                    ),
                  ),
                  TrendsLoaded(:final trends) when trends.days == 0 =>
                    const MessageView(
                      title: 'Pas encore de résultats',
                      message: 'La tendance apparaîtra au premier tour clos.',
                    ),
                  TrendsLoaded() => _Trends(state: state),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Trends extends StatelessWidget {
  const _Trends({required this.state});

  final TrendsLoaded state;

  @override
  Widget build(BuildContext context) {
    final TrendsLoaded(:trends, :candidates, :measure) = state;
    const gap = SizedBox(height: 32);
    return PageColumn(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          LeaderPanel(trends: trends, candidates: candidates),
          gap,
          RecordSection(trends: trends, candidates: candidates),
          gap,
          MomentumSection(trends: trends, candidates: candidates),
          gap,
          MovementSection(
            trends: trends,
            candidates: candidates,
            measure: measure,
          ),
        ],
      ),
    );
  }
}
