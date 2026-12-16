import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/resume_listener.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/candidates/bloc/candidate_bloc.dart';
import 'package:votidien/ui/features/candidates/views/candidate_flows.dart';
import 'package:votidien/ui/features/candidates/views/candidate_header.dart';
import 'package:votidien/ui/features/candidates/views/candidate_results.dart';

class CandidatePage extends StatelessWidget {
  const CandidatePage({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => CandidateBloc(
        candidateId: id,
        resultsRepository: context.read<ResultsRepository>(),
        candidateRepository: context.read<CandidateRepository>(),
      )..add(const CandidateRequested()),
      child: const CandidateView(),
    );
  }
}

class CandidateView extends StatelessWidget {
  const CandidateView({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<CandidateBloc>();
    return ResumeListener(
      onResume: () => bloc.add(const CandidateRequested()),
      child: Scaffold(
        body: BlocBuilder<CandidateBloc, CandidateState>(
          builder: (context, state) => switch (state) {
            CandidateLoading() => const _Waiting(child: LoadingView()),
            CandidateFailure() => _Waiting(
              child: UnavailableView(
                onRetry: () => bloc.add(const CandidateRequested()),
              ),
            ),
            CandidateMissing() => const _Waiting(
              child: MessageView(
                title: 'Candidat introuvable',
                message: "Ce candidat n'est pas dans la liste publiée.",
              ),
            ),
            CandidateLoaded() => _Sheet(state: state),
          },
        ),
      ),
    );
  }
}

/// Until the sheet can show, a plain top keeps the way back.
class _Waiting extends StatelessWidget {
  const _Waiting({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const TitlePanel(title: 'Candidat'),
        Expanded(child: child),
      ],
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.state});

  final CandidateLoaded state;

  @override
  Widget build(BuildContext context) {
    final CandidateLoaded(:candidate, :record, :candidates) = state;
    return StatusBarShield(
      child: PageColumn(
        child: ListView(
          padding: EdgeInsets.zero,
          // The blue of the header runs on past the column, to the edges.
          clipBehavior: Clip.none,
          children: [
            CandidateHeader(candidate: candidate),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CandidateResults(
                    candidate: candidate,
                    record: record,
                    candidates: candidates,
                  ),
                  const SizedBox(height: 32),
                  CandidateFlows(
                    candidate: candidate,
                    record: record,
                    candidates: candidates,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
