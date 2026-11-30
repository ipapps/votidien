import 'dart:async';

import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/one_line_name.dart';
import 'package:votidien/ui/core/open_link.dart';
import 'package:votidien/ui/core/party_logo.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/theme.dart';

/// The top of a candidate's sheet: the photo, the name as on the ballot, the
/// party and its logo, and the way to the programme.
class CandidateHeader extends StatelessWidget {
  const CandidateHeader({required this.candidate, super.key});

  final Candidate candidate;

  @override
  Widget build(BuildContext context) {
    return BluePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              tooltip: 'Retour',
              color: baroWhite,
              padding: EdgeInsets.zero,
              alignment: Alignment.centerLeft,
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Portrait(candidate: candidate, size: 88),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TwoLineName(
                      candidate.name,
                      style: displayStyle(36, color: baroWhite),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      candidate.party,
                      style: bodyStyle(15, color: baroWhite),
                    ),
                    const SizedBox(height: 4),
                    PartyLogo(candidate: candidate),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          BaroButton(
            label: 'Voir son programme',
            inverted: true,
            secondary: true,
            onPressed: () => unawaited(openLink(candidate.programUrl)),
          ),
        ],
      ),
    );
  }
}
