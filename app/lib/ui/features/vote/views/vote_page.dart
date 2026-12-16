import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/reminder_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/vote_repository.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/countdown.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/core/web_closed_view.dart';
import 'package:votidien/ui/features/vote/bloc/vote_bloc.dart';
import 'package:votidien/ui/features/vote/views/ballot.dart';
import 'package:votidien/ui/features/vote/views/candidate_list.dart';
import 'package:votidien/ui/features/vote/views/renewal_choice.dart';
import 'package:votidien/ui/features/vote/views/voted_view.dart';

class VotePage extends StatelessWidget {
  const VotePage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => VoteBloc(
        todayRepository: context.read<TodayRepository>(),
        candidateRepository: context.read<CandidateRepository>(),
        voteRepository: context.read<VoteRepository>(),
        reminderRepository: context.read<ReminderRepository>(),
        now: DateTime.now,
        random: Random(),
      )..add(const VoteStarted()),
      child: const VoteView(),
    );
  }
}

class VoteView extends StatelessWidget {
  const VoteView({this.offersRenewal = true, super.key});

  /// The website cannot tell when a renewal ends, so it does not offer one.
  final bool offersRenewal;

  Future<void> _signIn(BuildContext context) async {
    final bloc = context.read<VoteBloc>();
    final signedIn = await context.push<bool>('/connexion');
    bloc.add(VoteSignInFinished(signedIn: signedIn ?? false));
  }

  bool _needsSignIn(VoteState state) =>
      state is VoteBallot && state.signInNeeded;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BlocConsumer<VoteBloc, VoteState>(
        listenWhen: (previous, current) =>
            _needsSignIn(current) && !_needsSignIn(previous),
        listener: (context, state) => _signIn(context),
        builder: (context, state) => switch (state) {
          VoteLoading() => const LoadingView(),
          VoteFailure() => UnavailableView(
            onRetry: () => context.read<VoteBloc>().add(const VoteStarted()),
          ),
          VoteWebClosed() => const WebClosedView(),
          VoteClosed() => const _Message(
            title: 'Vote fermé',
            message: "Ce tour n'est pas ouvert pour le moment.",
          ),
          VoteAlreadyCast(:final closesAt, :final choice, :final blank) =>
            _Message(
              title: 'A voté',
              message: switch ((choice, blank)) {
                (_, true) =>
                  'Votre vote blanc est enregistré. '
                      'Résultats à ${hourText(closesAt)}.',
                (final Candidate candidate, _) =>
                  'Votre vote pour ${candidate.name} est enregistré. '
                      'Résultats à ${hourText(closesAt)}.',
                _ =>
                  'Votre vote de ce tour est déjà enregistré. '
                      'Résultats à ${hourText(closesAt)}.',
              },
            ),
          VoteDone(
            :final closesAt,
            :final renewing,
            :final extendsRenewal,
            :final offersReminders,
            :final ballotName,
          ) =>
            VotedView(
              closesAt: closesAt,
              ballotName: ballotName,
              renewing: renewing,
              extendsRenewal: extendsRenewal,
              offersReminders: offersReminders,
              onReminders: () => context.read<VoteBloc>().add(
                const VoteRemindersRequested(),
              ),
            ),
          VoteBallot() => _Ballot(
            ballot: state,
            offersRenewal: offersRenewal,
          ),
        },
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return MessageView(
      title: title,
      message: message,
      actionLabel: "Retour à l'accueil",
      onAction: () => context.pop(),
    );
  }
}

class _Ballot extends StatelessWidget {
  const _Ballot({required this.ballot, required this.offersRenewal});

  final VoteBallot ballot;
  final bool offersRenewal;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<VoteBloc>();
    final deadline = ballot.deadline;
    return PageColumn(
      child: Column(
        children: [
          TitlePanel(
            title: roundText(ballot.round),
            trailing: deadline == null
                ? null
                : TimeLeft(
                    deadline: deadline,
                    style: displayStyle(28, color: baroWhite, height: 1.2),
                    captionStyle: bodyStyle(15, color: baroWhite),
                  ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ballot.round == 1
                ? CandidateList(ballot: ballot)
                : DuelCards(ballot: ballot),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
              child: Column(
                children: [
                  if (offersRenewal)
                    RenewalChoice(
                      renew: ballot.renew,
                      keeps: ballot.keepsRenewal,
                      onChanged: ballot.submitting
                          ? null
                          : (renew) =>
                                bloc.add(VoteRenewalChanged(renew: renew)),
                    ),
                  if (ballot.problem)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        "Le vote n'a pas pu être envoyé. Réessayez.",
                        style: bodyStyle(15, color: baroRed),
                      ),
                    ),
                  BaroButton(
                    label: 'Voter',
                    caption: switch (offersRenewal && ballot.renew) {
                      false => null,
                      true when ballot.keepsRenewal =>
                        'reconduction prolongée de 7 jours',
                      true => 'vote reconduit sur 7 jours',
                    },
                    live: true,
                    onPressed: ballot.choice == null || ballot.submitting
                        ? null
                        : () => bloc.add(const VoteSubmitted()),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
