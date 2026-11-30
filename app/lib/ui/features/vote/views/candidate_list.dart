import 'package:flutter/material.dart';
import 'package:votidien/domain/models/ballot_choice.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/ui/core/candidate_row.dart';
import 'package:votidien/ui/core/dashed_line.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/vote/bloc/vote_bloc.dart';
import 'package:votidien/ui/features/vote/views/ballot.dart';
import 'package:votidien/ui/features/vote/views/blank_card.dart';

const _gap = 8.0;

/// The first round: every active candidate, in one column, then the blank
/// vote. The last vote of this phone comes first, set apart, so nobody has to
/// look for it; the rest keeps its random order.
class CandidateList extends StatelessWidget {
  const CandidateList({required this.ballot, super.key});

  final VoteBallot ballot;

  @override
  Widget build(BuildContext context) {
    final last = ballot.lastCandidate;
    final blankFirst = ballot.lastChoice is BlankChoice;
    final blank = BlankCard(selected: ballot.blankPicked);
    final first = switch ((last, blankFirst)) {
      (final Candidate candidate, _) => _card(candidate),
      (_, true) => blank,
      _ => null,
    };
    final rest = [
      for (final candidate in ballot.candidates)
        if (candidate != last) _card(candidate),
      if (!blankFirst) blank,
    ];
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        if (first != null) ...[
          const _LastVoteTitle(),
          first,
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: DashedLine(),
          ),
        ],
        for (final (index, card) in rest.indexed) ...[
          if (index > 0) const SizedBox(height: _gap),
          card,
        ],
      ],
    );
  }

  Widget _card(Candidate candidate) {
    final selected = candidate.id == ballot.pickedId;
    return BallotCard(
      candidate: candidate,
      selected: selected,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
        child: Row(
          children: [
            Portrait(candidate: candidate, size: 60),
            const SizedBox(width: 16),
            Expanded(
              child: CandidateName(
                candidate: candidate,
                nameColor: selected ? baroWhite : baroBlue,
                partyColor: selected ? baroWhite : baroMuted,
                twoLines: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LastVoteTitle extends StatelessWidget {
  const _LastVoteTitle();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, _gap),
      child: Semantics(
        header: true,
        child: Text(
          'Votre dernier vote',
          style: bodyStyle(15, weight: FontWeight.w700, color: baroBlue),
        ),
      ),
    );
  }
}
