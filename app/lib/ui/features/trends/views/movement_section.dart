import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/trends.dart';
import 'package:votidien/ui/core/baro_chip.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/trends/bloc/trends_bloc.dart';
import 'package:votidien/ui/features/trends/views/trend_rows.dart';

const Map<FlowMeasure, (String, String)> _measures = {
  FlowMeasure.daily: (
    'Jour',
    "Ce que font aujourd'hui les électeurs de chaque candidat d'hier.",
  ),
  FlowMeasure.transfers: (
    '1er au 2nd tour',
    'Où vont les voix des candidats éliminés du jour.',
  ),
  FlowMeasure.loyalty: (
    'Fidélité',
    "Part des votants qui n'ont jamais changé de candidat.",
  ),
};

/// Who changes their mind, always counted over everyone, never one person.
class MovementSection extends StatelessWidget {
  const MovementSection({
    required this.trends,
    required this.candidates,
    required this.measure,
    super.key,
  });

  final Trends trends;
  final Map<String, Candidate> candidates;
  final FlowMeasure measure;

  @override
  Widget build(BuildContext context) {
    final rows = _measureRows;
    final (_, explanation) = _measures[measure]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Mouvements'),
        const TrendLabel("Changements d'avis"),
        _turnover,
        const TrendLabel('Solde du jour'),
        ..._balances,
        const TrendLabel('En détail'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final MapEntry(key: chip, value: (label, _))
                in _measures.entries)
              BaroChip(
                label: label,
                selected: chip == measure,
                onTap: () => context.read<TrendsBloc>().add(
                  TrendsMeasureSelected(chip),
                ),
              ),
          ],
        ),
        TrendNote(explanation),
        if (rows.isEmpty)
          const TrendNote('Pas encore assez de votes pour cette mesure.')
        else
          ...rows,
      ],
    );
  }

  Widget get _turnover {
    final turnover = trends.turnover;
    if (turnover == null) return const TrendNote('Pas encore de mouvement.');
    return TrendRow(
      title: 'Ont changé de candidat',
      detail:
          '${thousandsText(turnover.changed)} sur '
          '${votersText(turnover.voters)}, depuis leur dernier vote',
      value: percentText(turnover.shareTenths),
    );
  }

  List<Widget> get _balances {
    String detail(Balance balance) {
      final arrived = countText(balance.arrived, 'arrivé', 'arrivés');
      final left = countText(balance.left, 'parti', 'partis');
      return 'Votants : $arrived, $left';
    }

    final rows = [
      for (final balance in [trends.gainer, trends.loser].nonNulls)
        if (candidates[balance.candidateId] case final candidate?)
          TrendRow.candidate(
            candidate: candidate,
            detail: detail(balance),
            value: signedText(balance.net),
          ),
    ];
    return rows.isEmpty ? const [TrendNote('Pas encore de mouvement.')] : rows;
  }

  List<Widget> get _measureRows {
    final shifts = trends.shifts;
    if (measure == FlowMeasure.loyalty) {
      return [
        for (final loyalty in shifts.loyalty)
          if (candidates[loyalty.candidateId] case final candidate?)
            LoyaltyRow(loyalty: loyalty, candidate: candidate),
      ];
    }
    final flows = measure == FlowMeasure.transfers
        ? shifts.transfers
        : shifts.daily;
    return [
      for (final flow in flows)
        if ((candidates[flow.fromId], candidates[flow.toId]) case (
          final from?,
          final to?,
        ))
          FlowRow(flow: flow, from: from, to: to),
    ];
  }
}
