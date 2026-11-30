import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/one_line_name.dart';
import 'package:votidien/ui/core/party_logo.dart';
import 'package:votidien/ui/core/pills.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/theme.dart';

/// A round's ranking: the leader on a card, then one row per candidate. Nobody
/// leads a round without votes, so everybody then keeps a plain row.
class RoundRanking extends StatelessWidget {
  const RoundRanking({
    required this.round,
    required this.candidates,
    super.key,
  });

  final RoundResult round;
  final Map<String, Candidate> candidates;

  String? _leadOver(Place leader) {
    final second = round.ranking.elementAtOrNull(1);
    final name = candidates[second?.candidateId]?.name;
    if (second == null || name == null) return null;
    if (leader.votes == second.votes) return 'À égalité avec $name';
    final gap = leader.shareTenths - second.shareTenths;
    return "${pointsText(gap)} d'écart avec $name";
  }

  @override
  Widget build(BuildContext context) {
    final first = round.ranking.firstOrNull;
    final leader = round.voters > 0 ? candidates[first?.candidateId] : null;
    return Column(
      children: [
        if ((leader, first) case (final leader?, final first?)) ...[
          LeaderCard(
            candidate: leader,
            place: first,
            lead: _leadOver(first),
          ),
          const SizedBox(height: 8),
        ],
        for (final place in round.ranking.skip(leader == null ? 0 : 1))
          if (candidates[place.candidateId] case final candidate?)
            RankRow(
              candidate: candidate,
              place: place,
              highestTenths: first?.shareTenths ?? 0,
            ),
      ],
    );
  }
}

/// The first place of a round, with its lead over the second.
class LeaderCard extends StatelessWidget {
  const LeaderCard({
    required this.candidate,
    required this.place,
    required this.lead,
    super.key,
  });

  final Candidate candidate;
  final Place place;
  final String? lead;

  @override
  Widget build(BuildContext context) {
    final lead = this.lead;
    return Material(
      color: baroBlue,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        container: true,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              DecoratedBox(
                decoration: const BoxDecoration(
                  color: baroWhite,
                  shape: BoxShape.circle,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Portrait(candidate: candidate, size: 92),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const StatusPill(label: 'En tête'),
                    const SizedBox(height: 8),
                    OneLineName(
                      candidate.name,
                      style: displayStyle(28, color: baroWhite),
                    ),
                    Text(
                      candidate.party,
                      style: bodyStyle(15, color: baroWhite),
                    ),
                    const SizedBox(height: 4),
                    PartyLogo(candidate: candidate, height: 24),
                    const SizedBox(height: 4),
                    Text(
                      percentText(place.shareTenths),
                      style: displayStyle(36, color: baroWhite),
                    ),
                    if (lead != null)
                      Text(lead, style: bodyStyle(15, color: baroWhite)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One candidate under the leader. Everybody gets the same thin neutral bar,
/// which starts at zero and reaches its end at the leader's share.
class RankRow extends StatelessWidget {
  const RankRow({
    required this.candidate,
    required this.place,
    required this.highestTenths,
    super.key,
  });

  final Candidate candidate;
  final Place place;
  final int highestTenths;

  @override
  Widget build(BuildContext context) {
    final fill = highestTenths == 0 ? 0.0 : place.shareTenths / highestTenths;
    return Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Portrait(candidate: candidate, size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OneLineName(
                          candidate.name,
                          style: bodyStyle(
                            17,
                            weight: FontWeight.w700,
                            color: baroBlue,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        percentText(place.shareTenths),
                        style: displayStyle(22, color: baroBlue),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  _ShareBar(fill: fill),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          candidate.party,
                          style: bodyStyle(13, color: baroMuted),
                        ),
                      ),
                      const SizedBox(width: 8),
                      PartyLogo(candidate: candidate, height: 20),
                    ],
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

class _ShareBar extends StatelessWidget {
  const _ShareBar({required this.fill});

  final double fill;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 4,
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: fill,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: baroMuted,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }
}
