import 'package:flutter/widgets.dart';

/// Calls [onResume] each time the app comes back to the foreground, and each
/// time the screen shows again: a tab left for another one keeps its screen,
/// with its tickers off, until it comes back.
class ResumeListener extends StatefulWidget {
  const ResumeListener({
    required this.onResume,
    required this.child,
    super.key,
  });

  final VoidCallback onResume;
  final Widget child;

  @override
  State<ResumeListener> createState() => _ResumeListenerState();
}

class _ResumeListenerState extends State<ResumeListener> {
  late final AppLifecycleListener _listener;
  bool? _shown;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(onResume: () => widget.onResume());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final shown = TickerMode.valuesOf(context).enabled;
    if (_shown == false && shown) widget.onResume();
    _shown = shown;
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
