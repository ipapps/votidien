import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/use_cases/rank_day.dart';
import 'package:votidien/ui/core/bar_race.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/share_capture.dart';
import 'package:votidien/ui/core/share_result.dart';
import 'package:votidien/ui/core/theme.dart';

/// The link of every share: the store of the phone, or the site.
final Uri shareLink = Uri.parse('https://votidien.ipapps.dev/app');

/// The width of the shared card, drawn three times larger.
const _cardWidth = 440.0;

typedef CardCapture = Future<Uint8List?> Function(
  BuildContext context, {
  required Widget card,
  required double width,
  Iterable<Uri> images,
});

/// « 1er tour du mardi 12 janvier sur Votidien : … » with the first two
/// candidates of the evening, then the invitation and the link.
String firstRoundShareText(
  RaceFrame frame,
  Map<String, Candidate> candidates,
) {
  // The order of the server, as in the race: the first two are the finalists.
  int count(String id) => frame.countOf(id, blankVote: false);
  final leaders = [...frame.shares.keys.where(candidates.containsKey)]
    ..sort((a, b) => compareContenders(a, count(a), b, count(b), candidates));
  final named = [
    for (final id in leaders.take(2))
      if (candidates[id] case final candidate?)
        '${candidate.name} ${percentText(frame.shares[id] ?? 0)}',
  ];
  return '1er tour du ${longDayText(frame.day)} sur Votidien : '
      '${named.join(', ')}. Et toi, tu votes pour qui ? '
      "C'est chaque jour, ici : $shareLink";
}

/// The picture that goes with the text: the race of the evening, standing
/// still, under the name of the app and above the link.
class FirstRoundCard extends StatelessWidget {
  const FirstRoundCard({
    required this.frame,
    required this.candidates,
    super.key,
  });

  final RaceFrame frame;
  final Map<String, Candidate> candidates;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: baroWhite,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: baroBlue,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
              child: Row(
                children: [
                  Text('Votidien', style: displayStyle(32, color: baroWhite)),
                  const Spacer(),
                  Text(
                    roundText(1),
                    style: bodyStyle(
                      17,
                      weight: FontWeight.w700,
                      color: baroWhite,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
            child: BarRace(frames: [frame], candidates: candidates),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  'Et toi, tu votes pour qui ?',
                  style: bodyStyle(
                    17,
                    weight: FontWeight.w700,
                    color: baroBlue,
                  ),
                ),
                Text(
                  '${shareLink.host}${shareLink.path}',
                  style: bodyStyle(15, color: baroMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The share icon beside the round tabs: the last first round, as a picture
/// and a text, to the sharing sheet of the phone.
class FirstRoundShareButton extends StatelessWidget {
  const FirstRoundShareButton({
    required this.frame,
    required this.candidates,
    this.capture = captureOffscreen,
    this.send = sendToShareSheet,
    super.key,
  });

  final RaceFrame frame;
  final Map<String, Candidate> candidates;
  final CardCapture capture;
  final ShareSender send;

  Future<void> _share(BuildContext context) async {
    final image = await capture(
      context,
      card: FirstRoundCard(frame: frame, candidates: candidates),
      width: _cardWidth,
      images: [
        for (final id in frame.shares.keys)
          if (candidates[id] case final candidate?) candidate.photoUrl,
      ],
    );
    if (image == null) return;
    await send(image, firstRoundShareText(frame, candidates));
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Partager le 1er tour',
      color: baroBlue,
      onPressed: () => _share(context),
      icon: Icon(Icons.adaptive.share),
    );
  }
}
