import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/ui/core/ballot_ceremony.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';

/// The moment of the vote: the whole screen turns blue, and the ballot goes
/// into the box before « A voté » is stamped.
class VotedView extends StatelessWidget {
  const VotedView({
    required this.closesAt,
    required this.renewing,
    required this.offersReminders,
    required this.onReminders,
    required this.extendsRenewal,
    this.ballotName,
    super.key,
  });

  final String closesAt;

  /// None for a blank vote.
  final String? ballotName;
  final bool renewing;

  /// The duel extended a running renewal, which keeps its candidate.
  final bool extendsRenewal;

  static const _renewed =
      'Votre vote sera reconduit pendant 7 jours. '
      'Chaque nouveau vote relance ces 7 jours.';
  static const _extended =
      'Votre reconduction en cours est prolongée de 7 jours, '
      'avec le même candidat.';
  final bool offersReminders;
  final VoidCallback onReminders;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ColoredBox(
        color: baroBlue,
        child: SafeArea(
          child: PageColumn(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Expanded(child: BallotCeremony(name: ballotName)),
                        const SizedBox(height: 12),
                        Text(
                          'Résultats à ${hourText(closesAt)}',
                          style: displayStyle(28, color: baroWhite),
                        ),
                        if (renewing) ...[
                          const SizedBox(height: 16),
                          Text(
                            extendsRenewal ? _extended : _renewed,
                            textAlign: TextAlign.center,
                            style: bodyStyle(15, color: baroWhite),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),
                  if (offersReminders) ...[
                    BaroButton(
                      label: 'Me prévenir à chaque rendez-vous',
                      inverted: true,
                      onPressed: onReminders,
                    ),
                    const SizedBox(height: 12),
                  ],
                  BaroButton(
                    label: "Retour à l'accueil",
                    inverted: true,
                    secondary: offersReminders,
                    onPressed: () => context.pop(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
