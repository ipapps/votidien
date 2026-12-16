import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:votidien/ui/core/theme.dart';

/// The blue block at the top of a screen, rounded towards the content. On a
/// wide screen, its blue runs to the edges and its content keeps to the column.
class BluePanel extends StatelessWidget {
  const BluePanel({required this.child, this.backdrop, super.key});

  static const _shape = BorderRadius.vertical(bottom: Radius.circular(32));

  final Widget child;

  /// Drawn under the content, across the whole panel, and cut to its shape.
  final Widget? backdrop;

  @override
  Widget build(BuildContext context) {
    final content = SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: baroWhite),
          child: child,
        ),
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // In the column of a wide screen, the blue runs on to its edges.
          final reach = max(
            0,
            (MediaQuery.sizeOf(context).width - constraints.maxWidth) / 2,
          ).toDouble();
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: -reach,
                right: -reach,
                top: 0,
                bottom: 0,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: baroBlue,
                    borderRadius: _shape,
                  ),
                ),
              ),
              // However wide the panel, its content keeps to the column.
              Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: pageMaxWidth),
                  child: SizedBox(
                    width: double.infinity,
                    child: Stack(
                      children: [
                        if (backdrop case final backdrop?)
                          Positioned.fill(
                            child: ClipRRect(
                              borderRadius: _shape,
                              child: backdrop,
                            ),
                          ),
                        content,
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Keeps the status bar on blue once a scrolling blue panel has gone up, so no
/// text ever slides under the clock.
class StatusBarShield extends StatelessWidget {
  const StatusBarShield({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: MediaQuery.paddingOf(context).top,
          child: const AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: ColoredBox(color: baroBlue),
          ),
        ),
      ],
    );
  }
}

/// A screen of its own, with the blue title and a back button.
class TitlePanel extends StatelessWidget {
  const TitlePanel({
    required this.title,
    this.subtitle,
    this.trailing,
    this.canGoBack = true,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool canGoBack;

  @override
  Widget build(BuildContext context) {
    return BluePanel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (canGoBack)
            IconButton(
              tooltip: 'Retour',
              color: baroWhite,
              padding: EdgeInsets.zero,
              alignment: Alignment.centerLeft,
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: displayStyle(36, color: baroWhite)),
                if (subtitle case final subtitle?)
                  Text(subtitle, style: bodyStyle(15, color: baroWhite)),
              ],
            ),
          ),
          if (trailing case final trailing?)
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.bottomRight,
                child: trailing,
              ),
            ),
        ],
      ),
    );
  }
}
