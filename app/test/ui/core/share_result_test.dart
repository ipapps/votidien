import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:votidien/ui/core/share_result.dart';

import '../../helpers/fixtures.dart';

class FakeSharePlatform extends SharePlatform with MockPlatformInterfaceMixin {
  ShareParams? shared;

  @override
  Future<ShareResult> share(ShareParams params) async {
    shared = params;
    return const ShareResult('', ShareResultStatus.success);
  }
}

/// The first bytes of every PNG file.
const _pngSignature = [137, 80, 78, 71, 13, 10, 26, 10];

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

  group('button', () {
    Future<void> pumpButton(WidgetTester tester, ShareSender send) async {
      final boundary = GlobalKey();
      await tester.pumpWidget(
        themed(
          Scaffold(
            body: Column(
              children: [
                RepaintBoundary(
                  key: boundary,
                  child: const ColoredBox(
                    color: Colors.blue,
                    child: SizedBox.square(dimension: 40),
                  ),
                ),
                ShareButton(boundaryKey: boundary, text: 'Texte', send: send),
              ],
            ),
          ),
        ),
      );
    }

    testWidgets('a tap sends a picture of the boundary, with the text', (
      tester,
    ) async {
      Uint8List? image;
      String? text;
      await pumpButton(tester, (bytes, sent) async {
        image = bytes;
        text = sent;
      });

      // The capture runs in real time, and takes longer on a busy machine.
      await tester.runAsync(() async {
        await tester.tap(find.text('Partager'));
        for (var waited = 0; text == null && waited < 100; waited++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });

      expect(text, 'Texte');
      expect(image?.take(_pngSignature.length), _pngSignature);
    });

    testWidgets('is only outlined, so the screen keeps one full button', (
      tester,
    ) async {
      await pumpButton(tester, (bytes, sent) async {});

      expect(find.widgetWithText(OutlinedButton, 'Partager'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });
  });
}
