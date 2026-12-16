import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/provider_button.dart';

import '../../helpers/fixtures.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    SignInProvider provider, {
    VoidCallback? onPressed,
  }) {
    return tester.pumpWidget(
      themed(
        Scaffold(
          body: ProviderButton(
            provider: provider,
            onPressed: onPressed ?? () {},
          ),
        ),
      ),
    );
  }

  final appleLogo = find.byWidgetPredicate(
    (widget) => widget is CustomPaint && widget.painter is AppleLogoPainter,
  );

  final googleLogo = find.byWidgetPredicate(
    (widget) =>
        widget is Image &&
        widget.image is AssetImage &&
        (widget.image as AssetImage).assetName == googleLogoAsset,
  );

  BrandColors? brandOf(WidgetTester tester) {
    return tester.widget<BaroButton>(find.byType(BaroButton)).brand;
  }

  group('Apple', () {
    testWidgets('black, with its logo in white', (tester) async {
      await show(tester, SignInProvider.apple);

      expect(find.text('Continuer avec Apple'), findsOneWidget);
      expect(brandOf(tester), appleColors);
      final painter =
          tester.widget<CustomPaint>(appleLogo).painter! as AppleLogoPainter;
      expect(painter.color, Colors.white);
      expect(googleLogo, findsNothing);
    });

    testWidgets('calls back', (tester) async {
      var taps = 0;
      await show(tester, SignInProvider.apple, onPressed: () => taps++);

      await tester.tap(find.text('Continuer avec Apple'));

      expect(taps, 1);
    });
  });

  group('Google', () {
    testWidgets('white, with the official G', (tester) async {
      await show(tester, SignInProvider.google);

      expect(find.text('Continuer avec Google'), findsOneWidget);
      expect(brandOf(tester), googleColors);
      expect(googleLogo, findsOneWidget);
      expect(appleLogo, findsNothing);
    });

    testWidgets('a screen reader hears the button, not the G', (
      tester,
    ) async {
      await show(tester, SignInProvider.google);

      expect(
        tester.getSemantics(find.text('Continuer avec Google')),
        isSemantics(
          label: 'Continuer avec Google',
          isButton: true,
          isImage: false,
        ),
      );
    });

    testWidgets('calls back', (tester) async {
      var taps = 0;
      await show(tester, SignInProvider.google, onPressed: () => taps++);

      await tester.tap(find.text('Continuer avec Google'));

      expect(taps, 1);
    });
  });
}
