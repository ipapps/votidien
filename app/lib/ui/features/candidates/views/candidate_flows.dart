import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/candidate_record.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/domain/use_cases/rank_day.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/trends/views/trend_rows.dart';

/// How many other candidates are named before the rest go together.
const _namedDepartures = 5;

/// A candidate's voters from one vote to the next, always counted over
/// everyone, never one person. Every share carries its number of voters.
class CandidateFlows extends StatelessWidget {
  const CandidateFlows({
    required this.candidate,
    required this.record,
    required this.candidates,
    super.key,
  });

  final Candidate candidate;
  final CandidateRecord record;
  final Map<String, Candidate> candidates;

  String get _pronoun => candidate.sex == Sex.female ? 'elle' : 'lui';

  @override
  Widget build(BuildContext context) {
    final day = record.flowsDay;
    final moved = record.leaving > 0 || record.arrivals > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle("D'un vote à l'autre"),
        if (day == null || !moved)
          const TrendNote('Pas encore de mouvement.')
        else ...[
          TrendNote(
            'Le ${longDayText(day)}, au 1er tour, comparé au vote '
            'précédent de chacun.',
          ),
          if (record.stayed case final stayed?)
            TrendRow(
              title: 'Restés avec $_pronoun',
              detail: votersText(stayed.voters),
              value: percentText(stayed.shareTenths),
            ),
          ..._departures,
          if (record.arrivals > 0)
            TrendRow(
              title: "Venus d'autres candidats",
              detail: '${votersText(record.arrivals)} vers $_pronoun',
              value: signedText(record.arrivals),
            ),
        ],
        if (record.loyalty case final loyalty?)
          TrendRow(
            title: 'Fidèles',
            detail:
                '${thousandsText(loyalty.loyal)} sur '
                '${votersText(loyalty.voters)}, sans jamais changer',
            value: percentText(loyalty.shareTenths),
          ),
      ],
    );
  }

  List<Widget> get _departures {
    final named = record.departures.take(_namedDepartures);
    final others = record.departures.skip(_namedDepartures);
    final rest = others.fold(0, (sum, flow) => sum + flow.voters);
    return [
      for (final flow in named)
        if (candidates[flow.toId] case final to?) _departure(flow, to),
      if (rest > 0)
        TrendRow(
          title: "Vers d'autres candidats",
          detail: votersText(rest),
          value: percentText(shareTenthsOf(rest, record.leaving)),
        ),
    ];
  }

  Widget _departure(VoterFlow flow, Candidate to) {
    final towards = to.sex == Sex.female ? 'elle' : 'lui';
    return TrendRow.candidate(
      candidate: to,
      detail: '${votersText(flow.voters)} partis vers $towards',
      value: percentText(flow.shareTenths),
    );
  }
}
