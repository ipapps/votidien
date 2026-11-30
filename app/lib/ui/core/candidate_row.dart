import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/ui/core/one_line_name.dart';
import 'package:votidien/ui/core/party_logo.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/theme.dart';

/// One candidate in a list. Everybody gets the same row.
class CandidateRow extends StatelessWidget {
  const CandidateRow({
    required this.candidate,
    this.trailing,
    this.onTap,
    super.key,
  });

  final Candidate candidate;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: baroLine)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 92),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Portrait(candidate: candidate, size: 66),
                const SizedBox(width: 16),
                Expanded(child: CandidateName(candidate: candidate)),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A candidate's name on a card or a row, and the blank vote beside them.
TextStyle candidateNameStyle(Color color) {
  return bodyStyle(20, weight: FontWeight.w700, color: color);
}

/// The name, the party and its logo, always together.
class CandidateName extends StatelessWidget {
  const CandidateName({
    required this.candidate,
    this.nameColor = baroBlue,
    this.partyColor = baroMuted,
    this.twoLines = false,
    super.key,
  });

  final Candidate candidate;
  final Color nameColor;
  final Color partyColor;

  /// The first name over the family name, as on the ballot.
  final bool twoLines;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (twoLines)
          TwoLineName(candidate.name, style: candidateNameStyle(nameColor))
        else
          OneLineName(candidate.name, style: candidateNameStyle(nameColor)),
        Text(candidate.party, style: bodyStyle(15, color: partyColor)),
        const SizedBox(height: 4),
        PartyLogo(candidate: candidate),
      ],
    );
  }
}
