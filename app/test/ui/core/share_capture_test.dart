import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/share_capture.dart';

/// The width and the height a PNG declares in its header.
(int, int) pngSize(Uint8List png) {
  final data = ByteData.sublistView(png);
  return (data.getUint32(16), data.getUint32(20));
}

/// A context on screen, which the capture borrows its theme from.
Future<BuildContext> contextOnScreen(WidgetTester tester) async {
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
  return context;
}

void main() {
  testWidgets('draws a card out of sight, three times larger', (tester) async {
    final context = await contextOnScreen(tester);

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

  testWidgets('waits for the photos before drawing', (tester) async {
    final context = await contextOnScreen(tester);
    final url = Uri.parse('https://cdn.test/photo.png');
    final cache = PaintingBinding.instance.imageCache;
    addTearDown(cache.clear);

    // The photo must resolve in the real zone, where the capture waits.
    await tester.runAsync(() async {
      final photo = Completer<ImageInfo>();
      cache.putIfAbsent(
        NetworkImage(url.toString()),
        () => OneFrameImageStreamCompleter(photo.future),
      );
      var drawn = false;
      final capture = captureOffscreen(
        context,
        card: const SizedBox(height: 10),
        width: 10,
        images: [url],
      ).then((_) => drawn = true);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(drawn, isFalse);

      photo.complete(ImageInfo(image: await createTestImage(cache: false)));
      await capture;
      expect(drawn, isTrue);
    });
  });

  testWidgets('lets go of the picture it drew', (tester) async {
    final context = await contextOnScreen(tester);
    final created = Set<ui.Image>.identity();
    final disposed = Set<ui.Image>.identity();
    void listen(ObjectEvent event) {
      if (event.object case final ui.Image image) {
        switch (event) {
          case ObjectCreated():
            created.add(image);
          case ObjectDisposed():
            disposed.add(image);
        }
      }
    }

    FlutterMemoryAllocations.instance.addListener(listen);
    addTearDown(() => FlutterMemoryAllocations.instance.removeListener(listen));

    await tester.runAsync(() async {
      await captureOffscreen(
        context,
        card: const SizedBox(height: 10),
        width: 10,
      );
    });

    expect(created, isNotEmpty);
    expect(disposed, containsAll(created));
  });

  testWidgets('takes down the tree it built', (tester) async {
    final context = await contextOnScreen(tester);
    final events = <String>[];

    await tester.runAsync(() async {
      await captureOffscreen(
        context,
        card: _Probe(events),
        width: 10,
      );
    });

    expect(events, ['init', 'dispose']);
  });
}

/// Writes down when the capture builds it and when it takes it down.
class _Probe extends StatefulWidget {
  const _Probe(this.events);

  final List<String> events;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.events.add('init');
  }

  @override
  void dispose() {
    widget.events.add('dispose');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox(height: 10);
}
