import 'dart:async';

import 'package:flutter/widgets.dart';

/// Calls [onResume] each time the screen shows again: the app comes back to
/// the foreground, or a tab left for another one comes back. A hidden tab
/// keeps its screen, with its tickers off, and is not called back.
///
/// [onSecond] comes each second while the screen shows, and never while it
/// is hidden: a screen nobody sees reads nothing from the network.
class ResumeListener extends StatefulWidget {
  const ResumeListener({
    required this.onResume,
    required this.child,
    this.onSecond,
    super.key,
  });

  final VoidCallback onResume;
  final VoidCallback? onSecond;
  final Widget child;

  @override
  State<ResumeListener> createState() => _ResumeListenerState();
}

class _ResumeListenerState extends State<ResumeListener> {
  late final AppLifecycleListener _listener;

  /// A screen that opens shown is no return.
  bool _tabShown = true;
  late bool _appShown;
  Timer? _seconds;

  @override
  void initState() {
    super.initState();
    _appShown = _isShown(WidgetsBinding.instance.lifecycleState);
    _listener = AppLifecycleListener(
      onResume: () {
        if (_tabShown) widget.onResume();
      },
      onStateChange: (state) {
        _appShown = _isShown(state);
        _count();
      },
    );
  }

  /// An app in front, even behind a system sheet, is seen.
  static bool _isShown(AppLifecycleState? state) => switch (state) {
    null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
    _ => false,
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown = TickerMode.valuesOf(context).enabled;
    if (!_tabShown && shown) widget.onResume();
    _tabShown = shown;
    _count();
  }

  /// Runs the seconds while the screen is seen, and only then.
  void _count() {
    final onSecond = widget.onSecond;
    if (onSecond == null || !_tabShown || !_appShown) {
      _seconds?.cancel();
      _seconds = null;
    } else {
      _seconds ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => widget.onSecond?.call(),
      );
    }
  }

  @override
  void dispose() {
    _seconds?.cancel();
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
