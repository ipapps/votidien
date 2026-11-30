import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/one_line_name.dart';
import 'package:votidien/ui/core/party_logo.dart';
import 'package:votidien/ui/core/pills.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/theme.dart';

/// The moment of the day: who wins the evening. The warning stays inside this
/// panel, because the panel is the image that gets shared.
class WinnerPanel extends StatelessWidget {
  const WinnerPanel({
    required this.day,
    required this.winner,
    required this.place,
    super.key,
  });

  final String day;
  final Candidate winner;
  final Place place;

  @override
  Widget build(BuildContext context) {
    return BluePanel(
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Retour',
                color: baroWhite,
                padding: EdgeInsets.zero,
                alignment: Alignment.centerLeft,
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: Text(
                  longDayText(day),
                  style: bodyStyle(
                    15,
                    weight: FontWeight.w600,
                    color: baroWhite,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: const BoxDecoration(
              color: baroWhite,
              shape: BoxShape.circle,
            ),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Portrait(candidate: winner, size: 168),
            ),
          ),
          const SizedBox(height: 12),
          TitlePill(label: '${winner.title} du jour'),
          const SizedBox(height: 8),
          OneLineName(
            winner.name,
            alignment: Alignment.center,
            style: displayStyle(36, color: baroWhite, height: 1.2),
          ),
          Text(
            winner.party,
            textAlign: TextAlign.center,
            style: bodyStyle(17, color: baroWhite),
          ),
          const SizedBox(height: 8),
          PartyLogo(
            candidate: winner,
            height: 36,
            alignment: Alignment.center,
          ),
          Text(
            percentText(place.shareTenths),
            style: displayStyle(54, color: baroWhite),
          ),
        ],
      ),
    );
  }
}

/// Two shares side by side, in two blues: only their width tells the sides
/// apart, so neither candidate gets a colour of the flag.
class DuelBar extends StatelessWidget {
  const DuelBar({required this.first, required this.second, super.key});

  final Place first;
  final Place second;

  @override
  Widget build(BuildContext context) {
    final firstFlex = first.shareTenths.clamp(1, 1000);
    final secondFlex = second.shareTenths.clamp(1, 1000);
    return SizedBox(
      height: 12,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: firstFlex,
            child: const _Segment(color: baroBlue),
          ),
          const SizedBox(width: 4),
          Expanded(
            flex: secondFlex,
            child: const _Segment(color: baroBlueLight),
          ),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }
}
