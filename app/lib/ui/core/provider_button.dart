import 'package:flutter/material.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:votidien/ui/core/baro_button.dart';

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
class ProviderButton extends StatelessWidget {
  const ProviderButton({
    required this.provider,
    required this.onPressed,
    super.key,
  });

  final SignInProvider provider;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return switch (provider) {
      SignInProvider.apple => BaroButton(
        label: provider.label,
        brand: appleColors,
        logo: const _AppleLogo(),
        onPressed: onPressed,
      ),
      SignInProvider.google => BaroButton(
        label: provider.label,
        brand: googleColors,
        logo: Image.asset(
          googleLogoAsset,
          height: 20,
          excludeFromSemantics: true,
        ),
        onPressed: onPressed,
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
