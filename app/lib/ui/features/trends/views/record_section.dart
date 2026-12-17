import 'dart:math';

import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/trends.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/text_scaling.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/trends/views/trend_rows.dart';

/// How many portraits the leaders show before the names alone tell the rest.
const _maxPortraits = 3;
const _portrait = 64.0;
const _portraitGap = 8.0;

/// The head of the tab: whoever won the most evenings, all of them when tied.
class LeaderPanel extends StatelessWidget {
  const LeaderPanel({
    required this.trends,
    required this.candidates,
    super.key,
  });

  final Trends trends;
  final Map<String, Candidate> candidates;

  @override
  Widget build(BuildContext context) {
    final leaders = [
      for (final tally in trends.leaders) ?candidates[tally.candidateId],
    ];
    final count = trends.leaders.firstOrNull?.count ?? 0;
    final won = countText(count, 'soirée gagnée', 'soirées gagnées');
    final tied = leaders.length > 1 ? ', à égalité' : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _title(leaders),
          style: bodyStyle(15, weight: FontWeight.w700, color: baroMuted),
        ),
        if (leaders.isEmpty)
          const TrendNote('Pas encore de soirée close.')
        else ...[
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final shown = leaders.take(_maxPortraits).toList();
              // The portraits grow with the text, as long as they share one
              // line.
              final size = min(
                _portrait * photoGrowth(context),
                constraints.maxWidth / shown.length - _portraitGap,
              );
              return Row(
                children: [
                  for (final leader in shown)
                    Padding(
                      padding: const EdgeInsets.only(right: _portraitGap),
                      child: Portrait(candidate: leader, size: size),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          WholeWordsText(
            namesText([for (final leader in leaders) leader.name]),
            style: displayStyle(36, color: baroBlue),
          ),
          Text(
            '$won sur ${thousandsText(trends.evenings)}$tied',
            style: bodyStyle(15, color: baroMuted),
          ),
        ],
      ],
    );
  }

  /// French agrees with the leaders, so a woman is « la plus élue ».
  static String _title(List<Candidate> leaders) {
    final women =
        leaders.isNotEmpty &&
        leaders.every((leader) => leader.sex == Sex.female);
    if (leaders.length > 1) return women ? 'Les plus élues' : 'Les plus élus';
    return women ? 'La plus élue' : 'Le plus élu';
  }
}

/// Evenings won, runs of evenings, and duels reached.
class RecordSection extends StatelessWidget {
  const RecordSection({
    required this.trends,
    required this.candidates,
    super.key,
  });

  final Trends trends;
  final Map<String, Candidate> candidates;

  String get _ofEvenings => 'sur ${thousandsText(trends.evenings)}';

  @override
  Widget build(BuildContext context) {
    final wins = _rows(
      trends.wins,
      (count) =>
          '${count > 1 ? 'soirées gagnées' : 'soirée gagnée'} '
          '$_ofEvenings',
    );
    final duels = _rows(
      trends.duels,
      (count) =>
          '${count > 1 ? 'duels disputés' : 'duel disputé'} '
          '$_ofEvenings ${trends.evenings > 1 ? 'soirées' : 'soirée'}',
    );
    final streaks = _streaks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Palmarès'),
        const TrendLabel('Soirées gagnées'),
        if (wins.isEmpty)
          const TrendNote('Pas encore de vainqueur.')
        else
          ...wins,
        const TrendLabel("Séries d'affilée"),
        if (streaks.isEmpty)
          const TrendNote('Pas encore de série.')
        else
          ...streaks,
        const TrendLabel('Duels disputés'),
        if (duels.isEmpty) const TrendNote('Pas encore de duel.') else ...duels,
      ],
    );
  }

  List<Widget> _rows(List<Tally> tallies, String Function(int) detail) {
    return [
      for (final Tally(:candidateId, :count) in tallies)
        if (candidates[candidateId] case final candidate?)
          TrendRow.candidate(
            candidate: candidate,
            detail: detail(count),
            value: thousandsText(count),
          ),
    ];
  }

  List<Widget> get _streaks {
    final current = trends.currentStreak;
    final record = trends.recordStreak;
    final ongoing = record == current;
    String evenings(Streak streak) {
      return streak.evenings > 1 ? 'soirées' : 'soirée';
    }

    return [
      if (current case final streak?)
        if (candidates[streak.candidateId] case final candidate?)
          TrendRow.candidate(
            candidate: candidate,
            detail: ongoing
                ? '${evenings(streak)}, record en cours'
                : '${evenings(streak)}, série en cours',
            value: thousandsText(streak.evenings),
          ),
      if (record case final streak? when !ongoing)
        if (candidates[streak.candidateId] case final candidate?)
          TrendRow.candidate(
            candidate: candidate,
            detail:
                "${evenings(streak)}, record jusqu'au "
                '${dateText(DateTime.parse(streak.lastDay))}',
            value: thousandsText(streak.evenings),
          ),
    ];
  }
}
