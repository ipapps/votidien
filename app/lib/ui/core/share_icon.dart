import 'package:flutter/material.dart';
import 'package:votidien/ui/core/theme.dart';

/// The share icon. While [onShare] makes its picture, which waits for the
/// photos, a wheel takes its place and more taps start nothing. Purely visual
/// state, so it stays in this widget.
class ShareIcon extends StatefulWidget {
  const ShareIcon({required this.tooltip, required this.onShare, super.key});

  final String tooltip;
  final Future<void> Function() onShare;

  @override
  State<ShareIcon> createState() => _ShareIconState();
}

class _ShareIconState extends State<ShareIcon> {
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      await widget.onShare();
    } on Exception {
      // The sheet of the phone could not open: there is nothing to undo.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: widget.tooltip,
      color: baroBlue,
      onPressed: _busy ? null : _share,
      icon: _busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: baroBlue,
              ),
            )
          : Icon(Icons.adaptive.share),
    );
  }
}
