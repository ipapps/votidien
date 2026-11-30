import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/share_capture.dart';

/// The width and the height a PNG declares in its header.
(int, int) pngSize(Uint8List png) {
  final data = ByteData.sublistView(png);
  return (data.getUint32(16), data.getUint32(20));
}

void main() {
  testWidgets('draws a card out of sight, three times larger', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (built) {
            context = built;
            return const SizedBox();
          },
        ),
      ),
    );

    Uint8List? png;
    await tester.runAsync(() async {
      png = await captureOffscreen(
        context,
        card: const ColoredBox(
          color: Colors.blue,
          child: SizedBox(height: 40),
        ),
        width: 100,
      );
    });

    expect(pngSize(png ?? Uint8List(0)), (300, 120));
    // Never on the screen.
    expect(
      find.byWidgetPredicate(
        (widget) => widget is ColoredBox && widget.color == Colors.blue,
      ),
      findsNothing,
    );
  });
}
