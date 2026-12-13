import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:votidien/data/repositories/web_vote_repository.dart';
import 'package:votidien/ui/features/site/bloc/site_bloc.dart';
import 'package:votidien/ui/features/site/views/site_page.dart';
import 'package:web_sign_in/web_sign_in.dart';

/// The same screen as the live view, with the way to vote. It is a page of its
/// own so that the live view holds no code of the vote.
class VotingSitePage extends StatelessWidget {
  const VotingSitePage({this.onCanVote = tellFrame, super.key});

  /// The showcase shows this page in a frame, and its own button follows.
  final void Function({required bool canVote}) onCanVote;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) =>
          openSite(context, votes: context.read<WebVoteRepository>()),
      child: BlocListener<SiteBloc, SiteState>(
        listener: (context, state) =>
            onCanVote(canVote: state is SiteLoaded && state.awaitsVote),
        child: const SiteView(),
      ),
    );
  }
}
