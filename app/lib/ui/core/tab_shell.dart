import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/ui/core/text_scaling.dart';
import 'package:votidien/ui/core/theme.dart';

/// In the order of the branches of the router.
const _tabs = ['Direct', 'Candidats', 'Tendances', 'À propos'];

const _labelSize = 15.0;

/// The least space on each side of a label, inside its tab.
const _labelMargin = 6.0;

TextStyle _labelStyle({required bool selected}) {
  return bodyStyle(
    _labelSize,
    weight: selected ? FontWeight.w700 : FontWeight.w500,
    color: selected ? baroBlue : baroMuted,
  );
}

/// One text size for the four labels: the one the phone asks, unless the
/// widest label, in bold, would then leave less than its margins in a tab
/// [tabWidth] wide.
TextScaler _labelScaler(BuildContext context, double tabWidth) {
  final widest = _tabs
      .map(
        (label) => textSize(
          context,
          label,
          _labelStyle(selected: true),
          textScaler: TextScaler.noScaling,
        ).width,
      )
      .reduce(max);
  final asked = MediaQuery.textScalerOf(context).scale(_labelSize) / _labelSize;
  return TextScaler.linear(min(asked, (tabWidth - 2 * _labelMargin) / widest));
}

/// The tabs. Words only: the moodboard bans generic icons.
class TabShell extends StatelessWidget {
  const TabShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: baroLine)),
        ),
        // On a tablet, the tabs stay under the column of the page.
        child: SafeArea(
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: pageMaxWidth),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final scaler = _labelScaler(
                    context,
                    constraints.maxWidth / _tabs.length,
                  );
                  return Row(
                    children: [
                      for (final (index, label) in _tabs.indexed)
                        Expanded(
                          child: _Tab(
                            label: label,
                            selected: index == shell.currentIndex,
                            textScaler: scaler,
                            // The chosen tab, tapped again, goes back to its
                            // start.
                            onTap: () => shell.goBranch(
                              index,
                              initialLocation: index == shell.currentIndex,
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.selected,
    required this.textScaler,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final TextScaler textScaler;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                maxLines: 1,
                textScaler: textScaler,
                style: _labelStyle(selected: selected),
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: 24,
                height: 4,
                child: ColoredBox(
                  color: selected ? baroRed : Colors.transparent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
