import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/text_scaling.dart';
import 'package:votidien/ui/core/theme.dart';

const _photo = 44.0;
const _arrow = 18.0;
const _facesGap = 12.0;
const _figureGap = 8.0;
const _textSize = 15.0;

TextStyle _titleStyle() {
  return bodyStyle(_textSize, weight: FontWeight.w700, color: baroBlue);
}

TextStyle _figureStyle() => displayStyle(22, color: baroBlue);

/// How much the photos of the tab grow: as much as its text.
double photoGrowth(BuildContext context) {
  return MediaQuery.textScalerOf(context).scale(_textSize) / _textSize;
}

/// Whether the rows of a column [width] wide put their text under the photos
/// and the figure: when, beside two photos and the widest figure, the text
/// would have less room than « sans changement » takes. The rows of a screen
/// share their width, so they all change together.
bool trendRowsStacked(BuildContext context, double width) {
  final figure = textSize(context, percentText(999), _figureStyle()).width;
  final room = width - 2 * _photo - _arrow - _facesGap - _figureGap - figure;
  return room < textSize(context, 'sans changement', _titleStyle()).width;
}

/// One figure of the tab: what it is about, its context, and the figure. A
/// large text puts the text under the photos and the figure, and the photos
/// grow with it.
class TrendRow extends StatelessWidget {
  const TrendRow({
    required this.title,
    required this.detail,
    required this.value,
    this.faces = const [],
    super.key,
  });

  /// A row about a candidate, with the portrait and the name.
  TrendRow.candidate({
    required Candidate candidate,
    required this.detail,
    required this.value,
    super.key,
  }) : title = candidate.name,
       faces = [candidate];

  /// One portrait, or two with an arrow from the first to the second.
  final List<Candidate> faces;
  final String title;
  final String detail;
  final String value;

  @override
  Widget build(BuildContext context) {
    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: _titleStyle()),
        Text(detail, style: bodyStyle(_textSize, color: baroMuted)),
      ],
    );
    final figure = Text(value, style: _figureStyle());
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: baroLine)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (!trendRowsStacked(context, constraints.maxWidth)) {
              return Row(
                children: [
                  if (faces.isNotEmpty) ...[
                    _Faces(faces: faces, size: _photo),
                    const SizedBox(width: _facesGap),
                  ],
                  Expanded(child: texts),
                  const SizedBox(width: _figureGap),
                  figure,
                ],
              );
            }
            final grow = photoGrowth(context);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: _figureGap,
              children: [
                Row(
                  children: [
                    if (faces.isNotEmpty)
                      _Faces(faces: faces, size: _photo * grow),
                    const Spacer(),
                    figure,
                  ],
                ),
                texts,
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The portraits of a row, an arrow between two.
class _Faces extends StatelessWidget {
  const _Faces({required this.faces, required this.size});

  final List<Candidate> faces;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, face) in faces.indexed) ...[
          if (index > 0)
            Icon(
              Icons.arrow_forward,
              color: baroMuted,
              size: size / _photo * _arrow,
            ),
          Portrait(candidate: face, size: size),
        ],
      ],
    );
  }
}

/// The name of one indicator, above its rows.
class TrendLabel extends StatelessWidget {
  const TrendLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 4),
      child: Text(
        label,
        style: bodyStyle(15, weight: FontWeight.w700, color: baroMuted),
      ),
    );
  }
}

/// A sentence of context, or what is missing.
class TrendNote extends StatelessWidget {
  const TrendNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(text, style: bodyStyle(15, color: baroMuted)),
    );
  }
}

/// Voters moving from one candidate to another, with their number.
class FlowRow extends StatelessWidget {
  const FlowRow({
    required this.flow,
    required this.from,
    required this.to,
    super.key,
  });

  final VoterFlow flow;
  final Candidate from;
  final Candidate to;

  @override
  Widget build(BuildContext context) {
    return TrendRow(
      faces: [from, to],
      title: from.id == to.id
          ? '${from.name}, sans changement'
          : '${from.name} vers ${to.name}',
      detail: votersText(flow.voters),
      value: percentText(flow.shareTenths),
    );
  }
}

/// The share of a candidate's voters who never changed their mind.
class LoyaltyRow extends StatelessWidget {
  const LoyaltyRow({
    required this.loyalty,
    required this.candidate,
    super.key,
  });

  final Loyalty loyalty;
  final Candidate candidate;

  @override
  Widget build(BuildContext context) {
    final loyal = thousandsText(loyalty.loyal);
    return TrendRow.candidate(
      candidate: candidate,
      detail: '$loyal sur ${votersText(loyalty.voters)}',
      value: percentText(loyalty.shareTenths),
    );
  }
}
