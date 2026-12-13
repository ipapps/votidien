import 'dart:async';

import 'package:flutter/material.dart';
import 'package:votidien/ui/core/open_link.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';

/// Where somebody without the app erases their votes.
final Uri erasurePageUrl = Uri.parse(
  'https://api.votidien.ipapps.dev/suppression',
);

/// A vote is a political opinion: the person agrees before the first one. The
/// app and the website say the same thing, up to [onWeb].
class VoteConsent extends StatelessWidget {
  const VoteConsent({this.onWeb = false, super.key});

  /// Adds the check of Cloudflare, and the page that erases one's votes.
  final bool onWeb;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Une voix par compte, par tour et par jour',
          style: bodyStyle(20, weight: FontWeight.w700, color: baroBlue),
        ),
        const SizedBox(height: 12),
        const _Point(
          'Pour limiter au maximum le spam et les bots, nous vous '
          'demandons de vous identifier avec Google ou Apple.',
        ),
        if (onWeb)
          const _Point(
            "Cloudflare vérifie ensuite que vous n'êtes pas un robot. Il voit "
            'votre adresse IP et votre navigateur, jamais votre vote.',
          ),
        const _Point(
          'De votre compte, nous ne lisons que son identifiant : ni '
          "e-mail, ni nom, ni photo, rien d'autre. Notre serveur le "
          "hache aussitôt avec une clé secrète et n'en garde que "
          "l'empreinte. Même si notre base de données était volée, "
          "personne ne pourrait remonter jusqu'à votre compte.",
        ),
        const _Point(
          'Nous aurions préféré une solution moins intrusive, mais '
          "nous n'en avons pas trouvé. Si vous avez une idée, "
          'écrivez-nous à ceo@ipapps.dev.',
        ),
        _Point(
          'Vos votes sont des opinions politiques. Ils restent reliés '
          "à votre empreinte d'un jour à l'autre, pour mesurer de "
          "façon globale les changements d'avis. En continuant, vous "
          'confirmez avoir 18 ans ou plus et vous acceptez leur '
          'enregistrement. Vous pouvez tout effacer '
          '${onWeb ? 'à tout moment.' : 'depuis À propos.'}',
        ),
        if (onWeb)
          TextLink(
            label: 'Effacer mes votes',
            onTap: () => unawaited(openLink(erasurePageUrl)),
          ),
      ],
    );
  }
}

class _Point extends StatelessWidget {
  const _Point(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(text, style: bodyStyle(15, color: baroMuted)),
    );
  }
}
