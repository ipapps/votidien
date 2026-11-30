import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/bar_race.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/round_tabs.dart';
import 'package:votidien/ui/features/home/views/latest_results.dart';

/// The last published results, as on the home screen of the app: the replay
/// of the first round, then the duel on its own timeline. Both come from the
/// home screen, so that the site and the app always show the same shares.
class SiteResults extends StatelessWidget {
  const SiteResults({
    required this.today,
    required this.day,
    required this.history,
    required this.candidates,
    super.key,
  });

  final Today today;
  final DayResult day;
  final List<DayResult> history;
  final Map<String, Candidate> candidates;

  @override
  Widget build(BuildContext context) {
    final frames = raceFrames(history, day);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EveningTitle(today: today, day: day),
        const SizedBox(height: 12),
        RoundTabs(
          initialRound: firstShownRound(today, day),
          first: frames.isEmpty
              ? PendingResults(
                  'Résultats du 1er tour à '
                  '${hourText(today.hours.firstCloses)}.',
                )
              : BarRace(frames: frames, candidates: candidates),
          second: SecondRound(
            today: today,
            day: day,
            history: history,
            candidates: candidates,
          ),
        ),
      ],
    );
  }
}
