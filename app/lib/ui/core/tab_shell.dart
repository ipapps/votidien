import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/ui/core/theme.dart';

/// In the order of the branches of the router.
const _tabs = ['Direct', 'Candidats', 'Tendances', 'À propos'];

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
              child: Row(
                children: [
                  for (final (index, label) in _tabs.indexed)
                    Expanded(
                      child: _Tab(
                        label: label,
                        selected: index == shell.currentIndex,
                        // The chosen tab, tapped again, goes back to its start.
                        onTap: () => shell.goBranch(
                          index,
                          initialLocation: index == shell.currentIndex,
                        ),
                      ),
                    ),
                ],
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
    required this.onTap,
  });

  final String label;
  final bool selected;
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
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: bodyStyle(
                    15,
                    weight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? baroBlue : baroMuted,
                  ),
                ),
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
