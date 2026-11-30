import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/one_line_name.dart';
import 'package:votidien/ui/core/party_logo.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/results/views/ranking.dart';
import 'package:votidien/ui/features/results/views/winner_panel.dart';

/// A closed round: who took part, then its duel or its ranking.
class RoundSection extends StatelessWidget {
  const RoundSection({
    required this.round,
    required this.candidates,
    super.key,
  });

  final RoundResult round;
  final Map<String, Candidate> candidates;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(roundText(round.round)),
        Text(
          votersText(round.voters),
          style: bodyStyle(15, color: baroMuted),
        ),
        if (round.blankVotes > 0)
          Text(
            blankText(round.blankVotes, round.voters),
            style: bodyStyle(15, color: baroMuted),
          ),
        const SizedBox(height: 12),
        if (round.round == 2 && round.ranking.length > 1)
          DuelSummary(round: round, candidates: candidates)
        else
          RoundRanking(round: round, candidates: candidates),
      ],
    );
  }
}

/// The duel face to face, with its bar. Only the numbers tell the two sides
/// apart.
class DuelSummary extends StatelessWidget {
  const DuelSummary({
    required this.round,
    required this.candidates,
    super.key,
  });

  final RoundResult round;
  final Map<String, Candidate> candidates;

  @override
  Widget build(BuildContext context) {
    final [first, second, ...] = round.ranking;
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            for (final place in [first, second])
              Expanded(
                child: _DuelSide(
                  place: place,
                  candidate: candidates[place.candidateId],
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        DuelBar(first: first, second: second),
      ],
    );
  }
}

class _DuelSide extends StatelessWidget {
  const _DuelSide({required this.place, required this.candidate});

  final Place place;
  final Candidate? candidate;

  @override
  Widget build(BuildContext context) {
    final known = candidate;
    return Semantics(
      container: true,
      child: Column(
        children: [
          Text(
            percentText(place.shareTenths),
            style: displayStyle(36, color: baroBlue),
          ),
          if (known != null) ...[
            const SizedBox(height: 8),
            Portrait(candidate: known, size: 108),
            const SizedBox(height: 8),
            OneLineName(
              known.name,
              alignment: Alignment.center,
              style: bodyStyle(17, weight: FontWeight.w700, color: baroBlue),
            ),
            Text(
              known.party,
              textAlign: TextAlign.center,
              style: bodyStyle(13, color: baroMuted),
            ),
            const SizedBox(height: 4),
            PartyLogo(
              candidate: known,
              height: 24,
              alignment: Alignment.center,
            ),
          ],
        ],
      ),
    );
  }
}
