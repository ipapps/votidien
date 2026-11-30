import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:votidien/ui/core/share_result.dart';

class FakeSharePlatform extends SharePlatform with MockPlatformInterfaceMixin {
  ShareParams? shared;

  @override
  Future<ShareResult> share(ShareParams params) async {
    shared = params;
    return const ShareResult('', ShareResultStatus.success);
  }
}

void main() {
  test('sends the image and the text to the sharing sheet', () async {
    final platform = FakeSharePlatform();
    SharePlatform.instance = platform;

    await sendToShareSheet(Uint8List.fromList([1, 2, 3]), 'Texte');

    final shared = platform.shared!;
    expect(shared.text, 'Texte');
    expect(shared.files?.single.mimeType, 'image/png');
    expect(await shared.files?.single.readAsBytes(), [1, 2, 3]);
  });
}
