import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/reminder_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/vote_repository.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/resume_listener.dart';
import 'package:votidien/ui/core/side_by_side.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/home/bloc/home_bloc.dart';
import 'package:votidien/ui/features/home/views/latest_results.dart';
import 'package:votidien/ui/features/home/views/live_panel.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => HomeBloc(
        todayRepository: context.read<TodayRepository>(),
        resultsRepository: context.read<ResultsRepository>(),
        candidateRepository: context.read<CandidateRepository>(),
        voteRepository: context.read<VoteRepository>(),
        reminderRepository: context.read<ReminderRepository>(),
        now: DateTime.now,
        random: Random(),
      )..add(const HomeRefreshed()),
      child: const HomeView(),
    );
  }
}

class HomeView extends StatelessWidget {
  const HomeView({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<HomeBloc>();
    return ResumeListener(
      onResume: () => bloc.add(const HomeRefreshed()),
      onSecond: () => bloc.add(const HomeTicked()),
      child: Scaffold(
        body: BlocConsumer<HomeBloc, HomeState>(
          listener: (context, state) {
            if (state is HomeUpdateRequired) context.go('/mise-a-jour');
          },
          builder: (context, state) => switch (state) {
            HomeLoading() || HomeUpdateRequired() => const LoadingView(),
            HomeFailure() => UnavailableView(
              onRetry: () => bloc.add(const HomeRefreshed()),
            ),
            HomeLoaded() => _Day(state: state),
          },
        ),
      ),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({required this.state});

  final HomeLoaded state;

  @override
  Widget build(BuildContext context) {
    if (state.today.status == AppStatus.silence) return const SilenceView();

    final closure = state.today.lastClosure;
    final latest = state.latest;
    final results = closure != null && latest != null
        ? LatestResults(
            today: state.today,
            day: latest,
            history: state.history,
            candidates: state.candidates,
          )
        : null;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= sideBySideFrom) {
          return SideBySide(
            panel: LivePanel(state: state),
            results: results,
          );
        }
        return StatusBarShield(
          child: PageColumn(
            child: ListView(
              padding: EdgeInsets.zero,
              // The blue of the panel runs on past the column, to the edges.
              clipBehavior: Clip.none,
              children: [
                LivePanel(state: state),
                if (results != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
                    child: results,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
