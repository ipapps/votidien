import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/trends.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/trends/views/trend_rows.dart';

/// The largest rise and fall of the week, and the turnout.
class MomentumSection extends StatelessWidget {
  const MomentumSection({
    required this.trends,
    required this.candidates,
    super.key,
  });

  final Trends trends;
  final Map<String, Candidate> candidates;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Dynamique'),
        const TrendLabel('Hausse et baisse de la semaine'),
        ..._week,
        const TrendLabel('Participation'),
        ..._turnout,
      ],
    );
  }

  List<Widget> get _week {
    final week = trends.week;
    if (week == null) {
      return const [TrendNote('Il faut une semaine de résultats.')];
    }
    return [
      TrendNote(
        'Le 1er tour du ${longDayText(week.toDay)}, '
        '${votersText(week.toVoters)}, comparé à celui du '
        '${longDayText(week.fromDay)}, ${votersText(week.fromVoters)}.',
      ),
      _move(week.rise, 'Plus forte hausse', 'Aucune hausse sur la semaine.'),
      _move(week.fall, 'Plus forte baisse', 'Aucune baisse sur la semaine.'),
    ];
  }

  Widget _move(ShareMove? move, String label, String none) {
    final candidate = candidates[move?.candidateId];
    if (move == null || candidate == null) return TrendNote(none);
    return TrendRow.candidate(
      candidate: candidate,
      detail:
          '$label, de ${percentText(move.fromTenths)} '
          'à ${percentText(move.toTenths)}',
      value: signedPointsText(move.gapTenths),
    );
  }

  List<Widget> get _turnout {
    final turnout = trends.turnout;
    if (turnout == null) return const [TrendNote('Pas encore de 1er tour.')];
    return [
      TrendRow(
        title: 'Dernier 1er tour',
        detail: 'Votants du ${longDayText(turnout.latestDay)}',
        value: thousandsText(turnout.latestVoters),
      ),
      TrendRow(
        title: 'Record',
        detail: 'Votants du ${longDayText(turnout.recordDay)}',
        value: thousandsText(turnout.recordVoters),
      ),
    ];
  }
}
