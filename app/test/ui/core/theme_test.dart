import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/theme.dart';

void main() {
  group('the text styles', () {
    test('the titles and the figures are in Anton', () {
      final style = displayStyle(36, color: baroRed);

      expect(style.fontFamily, 'Anton');
      expect(style.color, baroRed);
    });

    test('a weight moves the axis of the variable font', () {
      final bold = bodyStyle(15, weight: FontWeight.w700, color: baroMuted);

      expect(bold.fontFamily, 'Archivo');
      expect(bold.fontWeight, FontWeight.w700);
      expect(bold.fontVariations, [const FontVariation('wght', 700)]);
      expect(bold.color, baroMuted);
    });

    test('a text without a weight keeps the medium one', () {
      expect(bodyStyle(15).fontVariations, [const FontVariation('wght', 500)]);
    });
  });

  group('the theme', () {
    test('wears the colours of the flag', () {
      final colors = buildTheme().colorScheme;

      expect(colors.primary, baroBlue);
      expect(colors.onPrimary, baroWhite);
      expect(colors.secondary, baroRed);
      expect(colors.surface, baroWhite);
      expect(colors.onSurface, baroBlue);
      expect(colors.onSurfaceVariant, baroMuted);
    });

    test('a press leaves no grey splash', () {
      final theme = buildTheme();

      expect(theme.splashFactory, NoSplash.splashFactory);
      expect(theme.splashColor, Colors.transparent);
    });

    test('the switch of the theme follows its state', () {
      final track = buildTheme().switchTheme.trackColor!;

      expect(track.resolve({WidgetState.selected}), baroBlue);
      expect(track.resolve({}), baroOff);
    });
  });
}
