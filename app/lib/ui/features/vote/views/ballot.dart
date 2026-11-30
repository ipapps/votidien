import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/ui/core/candidate_row.dart';
import 'package:votidien/ui/core/one_line_name.dart';
import 'package:votidien/ui/core/open_link.dart';
import 'package:votidien/ui/core/party_logo.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/vote/bloc/vote_bloc.dart';
import 'package:votidien/ui/features/vote/views/blank_card.dart';

const _duelGap = 12.0;
const _rippleOnWhite = Color(0x1F002395);
const _rippleOnBlue = Color(0x33FFFFFF);
const _versusSize = 48.0;

/// The photos are nearly square: a narrower box would cut into a face.
const _duelPhotoRatio = 0.9;

/// A candidate card. A tap highlights it, with neither tick nor radio button,
/// and a second tap on the chosen card lets it go. The app has no splash, but
/// the ballot keeps a ripple: it is the one place where a touch must answer.
class BallotCard extends StatelessWidget {
  const BallotCard({
    required this.candidate,
    required this.selected,
    required this.child,
    this.overPhoto = false,
    super.key,
  });

  final Candidate candidate;
  final bool selected;
  final Widget child;

  /// The link to the card then sits on a white plate, to stay readable on any
  /// photo.
  final bool overPhoto;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Material(
            color: selected ? baroBlue : baroWhite,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: selected ? baroBlue : baroLine,
                width: 1.5,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              splashFactory: InkRipple.splashFactory,
              splashColor: selected ? _rippleOnBlue : _rippleOnWhite,
              highlightColor: Colors.transparent,
              onTap: () => context.read<VoteBloc>().add(
                VoteCandidatePicked(candidate.id),
              ),
              child: child,
            ),
          ),
          // Over a photo, the link sits at the top; in the list, it shares the
          // line of the logo, so a long name keeps the whole width.
          Positioned(
            top: overPhoto ? 8 : null,
            bottom: overPhoto ? null : 8,
            right: 8,
            child: Semantics(
              label: 'Programme de ${candidate.name}',
              excludeSemantics: true,
              button: true,
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: selected && !overPhoto
                      ? baroWhite
                      : baroBlue,
                  backgroundColor: overPhoto ? baroWhite : null,
                  minimumSize: const Size(48, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: const StadiumBorder(),
                  textStyle: bodyStyle(
                    15,
                    weight: FontWeight.w700,
                  ).copyWith(decoration: TextDecoration.underline),
                ),
                onPressed: () => openLink(candidate.programUrl),
                child: const Text('Programme'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The first round: every active candidate, in one column, then the blank
/// vote.
class CandidateList extends StatelessWidget {
  const CandidateList({required this.ballot, super.key});

  final VoteBallot ballot;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: ballot.candidates.length + 1,
      separatorBuilder: (context, index) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        if (index == ballot.candidates.length) {
          return BlankCard(selected: ballot.blankPicked);
        }
        final candidate = ballot.candidates[index];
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
      },
    );
  }
}

/// The second round: two cards of the same size, face to face, and the blank
/// vote under them. Their sides
/// change at each opening, like the order of the list, and no score shows
/// while the vote is open. They scroll when a small phone or a large text
/// leaves too little room.
class DuelCards extends StatelessWidget {
  const DuelCards({required this.ballot, super.key});

  final VoteBallot ballot;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = (constraints.maxWidth - 32 - _duelGap) / 2;
        final photoHeight = cardWidth / _duelPhotoRatio;
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: _duelGap,
                children: [
                  Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: _duelGap,
                          children: [
                            for (final candidate in ballot.candidates)
                              Expanded(
                                child: _DuelCard(
                                  candidate: candidate,
                                  selected: candidate.id == ballot.pickedId,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Positioned(
                        top: (photoHeight - _versusSize) / 2,
                        child: const _Versus(),
                      ),
                    ],
                  ),
                  BlankCard(selected: ballot.blankPicked),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DuelCard extends StatelessWidget {
  const _DuelCard({required this.candidate, required this.selected});

  final Candidate candidate;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return BallotCard(
      candidate: candidate,
      selected: selected,
      overPhoto: true,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: _duelPhotoRatio,
            child: PortraitPanel(candidate: candidate),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(
              children: [
                TwoLineName(
                  candidate.name,
                  alignment: Alignment.center,
                  style: candidateNameStyle(selected ? baroWhite : baroBlue),
                ),
                const SizedBox(height: 2),
                Text(
                  candidate.party,
                  textAlign: TextAlign.center,
                  style: bodyStyle(15, color: selected ? baroWhite : baroMuted),
                ),
              ],
            ),
          ),
          const Spacer(),
          const SizedBox(height: 8),
          PartyLogo(
            candidate: candidate,
            height: 24,
            alignment: Alignment.center,
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

/// Only decoration: a tap goes through it, and a screen reader skips it.
class _Versus extends StatelessWidget {
  const _Versus();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Container(
          width: _versusSize,
          height: _versusSize,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: baroBlue,
            shape: BoxShape.circle,
            border: Border.all(color: baroWhite, width: 3),
          ),
          child: Text('VS', style: displayStyle(22, color: baroWhite)),
        ),
      ),
    );
  }
}
