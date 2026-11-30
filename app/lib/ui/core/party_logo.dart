import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/ui/core/theme.dart';

/// Wide enough for a long wordmark to stay readable.
const double _widthPerHeight = 4.7;
const double _plate = 4;

/// The logo of a candidate's party. Everybody gets the same box, whatever the
/// shape of the logo, and the white plate inside only fits the logo, to keep it
/// readable on the blue panels. The party is always written next to it, so
/// nothing is lost without a logo.
class PartyLogo extends StatelessWidget {
  const PartyLogo({
    required this.candidate,
    this.height = 28,
    this.alignment = Alignment.centerLeft,
    super.key,
  });

  final Candidate candidate;
  final double height;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final url = candidate.logoUrl;
    return SizedBox(
      width: height * _widthPerHeight,
      height: height,
      child: url == null
          ? null
          : Align(
              alignment: alignment,
              child: Image.network(
                url.toString(),
                height: height - 2 * _plate,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
                // No plate before the logo arrives, so no empty white box.
                frameBuilder: (context, child, frame, wasSynchronous) =>
                    frame == null && !wasSynchronous
                    ? const SizedBox.shrink()
                    : DecoratedBox(
                        decoration: BoxDecoration(
                          color: baroWhite,
                          borderRadius: BorderRadius.circular(_plate),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(_plate),
                          child: child,
                        ),
                      ),
                errorBuilder: (context, error, stackTrace) =>
                    const SizedBox.shrink(),
              ),
            ),
    );
  }
}
