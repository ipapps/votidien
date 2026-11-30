import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/shifts.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/theme.dart';

/// One figure of the tab: what it is about, its context, and the figure.
class TrendRow extends StatelessWidget {
  const TrendRow({
    required this.title,
    required this.detail,
    required this.value,
    this.leading,
    super.key,
  });

  /// A row about a candidate, with the portrait and the name.
  TrendRow.candidate({
    required Candidate candidate,
    required this.detail,
    required this.value,
    super.key,
  }) : title = candidate.name,
       leading = Portrait(candidate: candidate, size: 44);

  final Widget? leading;
  final String title;
  final String detail;
  final String value;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: baroLine)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            if (leading case final leading?) ...[
              leading,
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: bodyStyle(
                      15,
                      weight: FontWeight.w700,
                      color: baroBlue,
                    ),
                  ),
                  Text(detail, style: bodyStyle(15, color: baroMuted)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(value, style: displayStyle(22, color: baroBlue)),
          ],
        ),
      ),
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
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Portrait(candidate: from, size: 44),
          const Icon(Icons.arrow_forward, color: baroMuted, size: 18),
          Portrait(candidate: to, size: 44),
        ],
      ),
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
