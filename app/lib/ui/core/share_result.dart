import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import 'package:votidien/ui/core/baro_button.dart';

const _imageScale = 3.0;

typedef ShareSender = Future<void> Function(Uint8List image, String text);

/// Opens the sharing sheet of the phone. Nothing goes through our servers.
Future<void> sendToShareSheet(Uint8List image, String text) async {
  await SharePlus.instance.share(
    ShareParams(
      text: text,
      files: [
        XFile.fromData(
          image,
          mimeType: 'image/png',
          name: 'votidien.png',
        ),
      ],
    ),
  );
}

/// Turns what sits under [boundaryKey] into an image, then shares it.
class ShareButton extends StatelessWidget {
  const ShareButton({
    required this.boundaryKey,
    required this.text,
    this.send = sendToShareSheet,
    super.key,
  });

  final GlobalKey boundaryKey;
  final String text;
  final ShareSender send;

  Future<void> _share() async {
    final boundary =
        boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: _imageScale);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await send(bytes!.buffer.asUint8List(), text);
  }

  @override
  Widget build(BuildContext context) {
    return BaroButton(label: 'Partager', onPressed: _share, secondary: true);
  }
}
