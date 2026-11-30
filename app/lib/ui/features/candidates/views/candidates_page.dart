import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/candidate_row.dart';
import 'package:votidien/ui/core/resume_listener.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/candidates/bloc/candidates_bloc.dart';

class CandidatesPage extends StatelessWidget {
  const CandidatesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => CandidatesBloc(
        candidateRepository: context.read<CandidateRepository>(),
      )..add(const CandidatesRequested()),
      child: const CandidatesView(),
    );
  }
}

/// A directory: the same row for everybody, and no score.
class CandidatesView extends StatelessWidget {
  const CandidatesView({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<CandidatesBloc>();
    return ResumeListener(
      onResume: () => bloc.add(const CandidatesRequested()),
      child: Scaffold(
        body: Column(
          children: [
            const TitlePanel(
              title: 'Candidats',
              subtitle: 'Par ordre alphabétique',
              canGoBack: false,
            ),
            Expanded(
              child: BlocBuilder<CandidatesBloc, CandidatesState>(
                builder: (context, state) => switch (state) {
                  CandidatesLoading() => const LoadingView(),
                  CandidatesFailure() => UnavailableView(
                    onRetry: () => bloc.add(const CandidatesRequested()),
                  ),
                  CandidatesLoaded(:final candidates) when candidates.isEmpty =>
                    const MessageView(
                      title: 'Pas encore de candidats',
                      message: 'La liste apparaîtra dès sa publication.',
                    ),
                  CandidatesLoaded(:final candidates) => PageColumn(
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      itemCount: candidates.length,
                      itemBuilder: (context, index) {
                        final candidate = candidates[index];
                        return CandidateRow(
                          candidate: candidate,
                          onTap: () => context.go('/candidats/${candidate.id}'),
                        );
                      },
                    ),
                  ),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
