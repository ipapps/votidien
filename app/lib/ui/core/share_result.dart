import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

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
