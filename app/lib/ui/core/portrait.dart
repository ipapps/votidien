import 'package:flutter/material.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/ui/core/theme.dart';

/// The real photo of a candidate, in natural colours. While it cannot load, a
/// neutral disc of the same size keeps the list fair.
class Portrait extends StatelessWidget {
  const Portrait({required this.candidate, required this.size, super.key});

  final Candidate candidate;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initials = _Initials(name: candidate.name, size: size);
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: Image.network(
          candidate.photoUrl.toString(),
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          errorBuilder: (context, error, stackTrace) => initials,
        ),
      ),
    );
  }
}

/// The same photo, filling a card: its shape comes from the card.
class PortraitPanel extends StatelessWidget {
  const PortraitPanel({required this.candidate, super.key});

  static const double _initialsSize = 96;

  final Candidate candidate;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      candidate.photoUrl.toString(),
      fit: BoxFit.cover,
      alignment: Alignment.topCenter,
      excludeFromSemantics: true,
      errorBuilder: (context, error, stackTrace) =>
          _Initials(name: candidate.name, size: _initialsSize),
    );
  }
}

class _Initials extends StatelessWidget {
  const _Initials({required this.name, required this.size});

  final String name;
  final double size;

  String get _letters {
    return name
        .split(' ')
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => word.substring(0, 1).toUpperCase())
        .join();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: baroOff,
      child: Center(
        child: ExcludeSemantics(
          // Drawn like the photo they stand for: the text size of the phone
          // leaves them as they are.
          child: Text(
            _letters,
            textScaler: TextScaler.noScaling,
            style: bodyStyle(
              size * 0.34,
              weight: FontWeight.w700,
              color: baroBlue,
            ),
          ),
        ),
      ),
    );
  }
}
