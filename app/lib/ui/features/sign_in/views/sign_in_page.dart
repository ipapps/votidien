import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:votidien/data/repositories/session_repository.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/sign_in/bloc/sign_in_bloc.dart';

class SignInPage extends StatelessWidget {
  const SignInPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) =>
          SignInBloc(repository: context.read<SessionRepository>()),
      child: const SignInView(),
    );
  }
}

class SignInView extends StatelessWidget {
  const SignInView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BlocConsumer<SignInBloc, SignInState>(
        listener: (context, state) {
          if (state is SignInDone) context.pop(true);
        },
        builder: (context, state) => switch (state) {
          SignInWorking() || SignInDone() => const LoadingView(),
          SignInIdle() => _Consent(state: state),
        },
      ),
    );
  }
}

/// A vote is a political opinion: the person agrees before the first one.
class _Consent extends StatelessWidget {
  const _Consent({required this.state});

  final SignInIdle state;

  @override
  Widget build(BuildContext context) {
    return PageColumn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TitlePanel(title: 'Identification'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  'Une voix par compte, par tour et par jour',
                  style: bodyStyle(
                    20,
                    weight: FontWeight.w700,
                    color: baroBlue,
                  ),
                ),
                const SizedBox(height: 12),
                const _Point(
                  'Pour limiter au maximum le spam et les bots, nous vous '
                  'demandons de vous identifier avec Google ou Apple.',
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
                const _Point(
                  'Vos votes sont des opinions politiques. Ils restent reliés '
                  "à votre empreinte d'un jour à l'autre, pour mesurer de "
                  "façon globale les changements d'avis. En continuant, vous "
                  'confirmez avoir 18 ans ou plus et vous acceptez leur '
                  'enregistrement. Vous pouvez tout effacer depuis À propos.',
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
              child: Column(
                children: [
                  if (state.failed)
                    Text(
                      'La connexion a échoué. Réessayez.',
                      style: bodyStyle(15, color: baroRed),
                    ),
                  for (final provider in state.providers)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: _ProviderButton(provider: provider),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Apple: black, with its logo in white. Its rules refuse any other color.
const appleColors = BrandColors(fill: Colors.black, text: Colors.white);

/// Google: the light theme of its branding guidelines.
const googleColors = BrandColors(
  fill: Colors.white,
  text: Color(0xFF1F1F1F),
  stroke: Color(0xFF747775),
);

/// The buttons of the app, in the font of the app, with the colors and the
/// logo that Apple and Google ask for.
class _ProviderButton extends StatelessWidget {
  const _ProviderButton({required this.provider});

  final SignInProvider provider;

  @override
  Widget build(BuildContext context) {
    void signIn() => context.read<SignInBloc>().add(SignInRequested(provider));
    return switch (provider) {
      SignInProvider.apple => BaroButton(
        label: provider.label,
        brand: appleColors,
        logo: const _AppleLogo(),
        onPressed: signIn,
      ),
      SignInProvider.google => BaroButton(
        label: provider.label,
        brand: googleColors,
        logo: Image.asset(
          googleLogoAsset,
          height: 20,
          excludeFromSemantics: true,
        ),
        onPressed: signIn,
      ),
    };
  }
}

/// The official G, downloaded from the branding guidelines of Google, which
/// forbid any other version: neither resized out of shape nor recolored.
const googleLogoAsset = 'assets/logos/google_g.png';

/// The logo drawn by the sign_in_with_apple package, at the height of the
/// words, a little raised so that it sits on their line.
class _AppleLogo extends StatelessWidget {
  const _AppleLogo();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(bottom: 3),
      child: SizedBox(
        width: 16,
        height: 20,
        child: CustomPaint(painter: AppleLogoPainter(color: Colors.white)),
      ),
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
