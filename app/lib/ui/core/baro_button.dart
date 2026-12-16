import 'package:flutter/material.dart';
import 'package:votidien/ui/core/theme.dart';

/// The colors that Apple or Google impose on their sign-in button.
class BrandColors {
  const BrandColors({required this.fill, required this.text, this.stroke});

  final Color fill;
  final Color text;

  /// A thin line around the button, when its fill is as light as the page.
  final Color? stroke;
}

/// The one big button of a screen. Blue on white, or white on the blue panel.
/// A [live] button is red, the colour of what happens now: the vote that is
/// open. A [secondary] button is only outlined, so a screen keeps a
/// single full one.
/// A sign-in button takes the [brand] colors instead, and a [logo] before its
/// label.
class BaroButton extends StatelessWidget {
  const BaroButton({
    required this.label,
    required this.onPressed,
    this.inverted = false,
    this.secondary = false,
    this.live = false,
    this.brand,
    this.logo,
    this.caption,
    super.key,
  });

  /// The least height: with large text, the button grows with its label.
  static const height = 56.0;

  final String label;

  /// Null shows the button as disabled.
  final VoidCallback? onPressed;
  final bool inverted;
  final bool secondary;
  final bool live;
  final BrandColors? brand;
  final Widget? logo;

  /// A second line under the label, in small.
  final String? caption;

  Widget get _content {
    final text = switch (caption) {
      final caption? => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, textAlign: TextAlign.center),
          Text(caption, style: bodyStyle(13), textAlign: TextAlign.center),
        ],
      ),
      null => Text(label, textAlign: TextAlign.center),
    };
    return switch (logo) {
      final logo? => Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          logo,
          Flexible(child: text),
        ],
      ),
      null => text,
    };
  }

  @override
  Widget build(BuildContext context) {
    final ink = inverted ? baroWhite : baroBlue;
    final textStyle = bodyStyle(17, weight: FontWeight.w700);
    const minimumSize = Size(64, height);
    const padding = EdgeInsets.symmetric(horizontal: 24, vertical: 10);
    return SizedBox(
      width: double.infinity,
      child: secondary
          ? OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: ink,
                side: BorderSide(color: ink, width: 1.5),
                textStyle: textStyle,
                minimumSize: minimumSize,
                padding: padding,
                shape: const StadiumBorder(),
              ),
              onPressed: onPressed,
              child: _content,
            )
          : FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: brand?.fill ?? (live ? baroRed : ink),
                foregroundColor:
                    brand?.text ?? (inverted && !live ? baroBlue : baroWhite),
                side: switch (brand?.stroke) {
                  final stroke? => BorderSide(color: stroke),
                  null => null,
                },
                disabledBackgroundColor: baroOff,
                disabledForegroundColor: baroMuted,
                textStyle: textStyle,
                minimumSize: minimumSize,
                padding: padding,
                shape: const StadiumBorder(),
              ),
              onPressed: onPressed,
              child: _content,
            ),
    );
  }
}
