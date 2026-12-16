import 'package:flutter/material.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/theme.dart';

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(child: CircularProgressIndicator());
  }
}

/// A whole screen that has one thing to say, with an optional way out.
class MessageView extends StatelessWidget {
  const MessageView({
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return PageColumn(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: displayStyle(36, color: baroBlue),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: bodyStyle(15, color: baroMuted),
            ),
            if (actionLabel case final label?) ...[
              const SizedBox(height: 28),
              BaroButton(label: label, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}

/// Could not load: the same words everywhere, and never « it is over ».
class UnavailableView extends StatelessWidget {
  const UnavailableView({required this.onRetry, super.key});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return MessageView(
      title: 'Indisponible',
      message: "Impossible de charger les données pour l'instant.",
      actionLabel: 'Réessayer',
      onAction: onRetry,
    );
  }
}

class SilenceView extends StatelessWidget {
  const SilenceView({super.key});

  @override
  Widget build(BuildContext context) {
    return const MessageView(
      title: 'Silence',
      message:
          "Autour de chaque tour de l'élection, le vote est coupé. "
          'Les onglets Candidats et Tendances restent ouverts.',
    );
  }
}

/// One column, however wide the screen is. What runs past the column, as the
/// blue of a panel does, is cut at the edges of the page.
class PageColumn extends StatelessWidget {
  const PageColumn({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: pageMaxWidth),
          child: child,
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: bodyStyle(17, weight: FontWeight.w700, color: baroBlue),
    );
  }
}

/// A plain text link, large enough for a thumb.
class TextLink extends StatelessWidget {
  const TextLink({required this.label, required this.onTap, super.key});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              style: bodyStyle(
                17,
                weight: FontWeight.w600,
                color: baroBlue,
              ).copyWith(decoration: TextDecoration.underline),
            ),
          ),
        ),
      ),
    );
  }
}
