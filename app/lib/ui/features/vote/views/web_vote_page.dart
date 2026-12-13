import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/web_vote_repository.dart';
import 'package:votidien/ui/features/vote/bloc/vote_bloc.dart';
import 'package:votidien/ui/features/vote/views/vote_page.dart';

/// The ballot of the website: the one of the app, without what needs a phone.
class WebVotePage extends StatelessWidget {
  const WebVotePage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => VoteBloc(
        todayRepository: context.read<TodayRepository>(),
        candidateRepository: context.read<CandidateRepository>(),
        voteRepository: context.read<WebVoteRepository>(),
        now: DateTime.now,
        random: Random(),
      )..add(const VoteStarted()),
      child: const VoteView(offersRenewal: false),
    );
  }
}
