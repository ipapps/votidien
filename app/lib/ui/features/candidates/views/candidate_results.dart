import 'dart:math';

import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/candidate_record.dart';
import 'package:votidien/domain/use_cases/share_series.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/share_chart.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/trends/views/trend_rows.dart';

/// The curve in words, for a screen reader: where it starts and ends, and how
/// high and low it went.
String curveText(List<String> evenings, List<int> shares) {
  final points = [
    for (final (index, share) in shares.indexed)
      if (evenings.elementAtOrNull(index) case final day?)
        '${percentText(share)} le ${longDayText(day)}',
  ];
  final kept = shares.take(points.length);
  return switch (points) {
    [] => '',
    [final only] => '$only.',
    [final first, ..., final last] =>
      'De $first à $last, au plus haut ${percentText(kept.reduce(max))}, '
          'au plus bas ${percentText(kept.reduce(min))}.',
  };
}

/// « 1er », « 3e ».
String rankText(int rank) => rank == 1 ? '1er' : '${rank}e';

/// What the closed evenings say of a candidate: the last first round, the
/// curve of the last fourteen, the duels and the wins since the launch. The
/// shares are those of the votes for a candidate.
class CandidateResults extends StatelessWidget {
  const CandidateResults({
    required this.candidate,
    required this.record,
    required this.candidates,
    super.key,
  });

  final Candidate candidate;
  final CandidateRecord record;
  final Map<String, Candidate> candidates;

  @override
  Widget build(BuildContext context) {
    final latest = record.latest;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Sur Votidien'),
        if (latest == null)
          const TrendNote('Pas encore de résultats.')
        else ...[
          _latest(latest),
          const TrendLabel('Sa part au 1er tour, soir après soir'),
          ShareChart(
            lines: chartLinesOf([
              ShareSeries(candidateId: candidate.id, shares: record.shares),
            ], candidates),
            labels: [for (final day in record.evenings) shortDayText(day)],
            description: curveText(record.evenings, record.shares),
          ),
          const SizedBox(height: 8),
          TrendRow(
            title: candidate.sex == Sex.female
                ? 'Qualifiée pour le 2nd tour'
                : 'Qualifié pour le 2nd tour',
            detail:
                'Sur ${countText(record.duelEvenings, 'soir', 'soirs')} '
                'de duel depuis le lancement',
            value: countText(record.duels, 'soir', 'soirs'),
          ),
          TrendRow(
            title: '${candidate.title} du jour',
            detail: 'Depuis le lancement',
            value: countText(record.wins, 'soir', 'soirs'),
          ),
        ],
      ],
    );
  }

  Widget _latest(RoundPlace latest) {
    final share = percentText(latest.shareTenths);
    return TrendRow(
      title: 'Dernier 1er tour',
      detail: '${longDayText(latest.day)}, ${votersText(latest.voters)}',
      value: switch (latest.rank) {
        final rank? => '$share · ${rankText(rank)}',
        null => share,
      },
    );
  }
}
