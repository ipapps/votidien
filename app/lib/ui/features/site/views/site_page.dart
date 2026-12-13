import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/vote_repository.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/resume_listener.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/site/bloc/site_bloc.dart';
import 'package:votidien/ui/features/site/views/site_panel.dart';
import 'package:votidien/ui/features/site/views/site_results.dart';

/// From this width, the results sit beside the panel instead of under it.
const _wideFrom = 900.0;

/// The width of the left column on a wide screen.
const _sideWidth = 400.0;

/// [votes] is only there on the voting page.
SiteBloc openSite(BuildContext context, {BallotRepository? votes}) {
  return SiteBloc(
    todayRepository: context.read<TodayRepository>(),
    resultsRepository: context.read<ResultsRepository>(),
    candidateRepository: context.read<CandidateRepository>(),
    voteRepository: votes,
    ticks: Stream<void>.periodic(const Duration(seconds: 1)),
    now: DateTime.now,
    random: Random(),
  )..add(const SiteRefreshed());
}

/// The live view: the home screen of the app, read only.
class SitePage extends StatelessWidget {
  const SitePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const BlocProvider(create: openSite, child: SiteView());
  }
}

class SiteView extends StatelessWidget {
  const SiteView({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<SiteBloc>();
    return ResumeListener(
      onResume: () => bloc.add(const SiteRefreshed()),
      child: Scaffold(
        body: BlocBuilder<SiteBloc, SiteState>(
          builder: (context, state) => switch (state) {
            SiteLoading() => const LoadingView(),
            SiteFailure() => UnavailableView(
              onRetry: () => bloc.add(const SiteRefreshed()),
            ),
            SiteUpdateRequired() => const MessageView(
              title: 'Nouvelle version',
              message: 'Rechargez la page pour la voir.',
            ),
            SiteLoaded() => LayoutBuilder(
              builder: (context, constraints) =>
                  constraints.maxWidth < _wideFrom
                  ? _Narrow(state: state)
                  : _Wide(state: state),
            ),
          },
        ),
      ),
    );
  }
}

/// The results, unless the silence hides them, as in the app.
Widget? _results(SiteLoaded state) {
  final latest = state.latest;
  if (state.today.status == AppStatus.silence) return null;
  if (state.today.lastClosure == null || latest == null) return null;
  return SiteResults(
    today: state.today,
    day: latest,
    history: state.history,
    candidates: state.candidates,
  );
}

/// One column, in the order of the home screen of the app. The showcase of
/// the root shows it in a phone, and holds the badges and the footer itself.
class _Narrow extends StatelessWidget {
  const _Narrow({required this.state});

  final SiteLoaded state;

  @override
  Widget build(BuildContext context) {
    final results = _results(state);
    return PageColumn(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          BluePanel(child: SitePanel(state: state)),
          if (results != null)
            Padding(padding: const EdgeInsets.all(24), child: results),
        ],
      ),
    );
  }
}

/// The panel on the left, the results on the right.
class _Wide extends StatelessWidget {
  const _Wide({required this.state});

  final SiteLoaded state;

  @override
  Widget build(BuildContext context) {
    final results = _results(state);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: _sideWidth + 48 + pageMaxWidth,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: _sideWidth,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(32),
                  child: BluePanel(child: SitePanel(state: state)),
                ),
              ),
              const SizedBox(width: 48),
              Expanded(child: results ?? const SizedBox.shrink()),
            ],
          ),
        ),
      ),
    );
  }
}
