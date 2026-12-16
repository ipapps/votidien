import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/party_logo.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/cached_image.dart';
import '../../helpers/fixtures.dart';

void main() {
  final url = Uri.parse('https://cdn.test/logo.png');

  Widget screen(Widget child) => themed(Scaffold(body: child));

  Widget logoOf(Uri? logo) {
    return screen(PartyLogo(candidate: candidate('zoe', logoUrl: logo)));
  }

  /// The white plate behind the logo.
  final plate = find.descendant(
    of: find.byType(PartyLogo),
    matching: find.byType(DecoratedBox),
  );

  /// Puts in the image cache a logo that arrives once [arrival] completes.
  void logoOnItsWay(WidgetTester tester, Completer<ImageInfo> arrival) {
    final cache = PaintingBinding.instance.imageCache;
    addTearDown(cache.clear);
    cache.putIfAbsent(
      NetworkImage(url.toString()),
      () => OneFrameImageStreamCompleter(arrival.future),
    );
  }

  testWidgets('a candidate without a logo gets no picture', (tester) async {
    await tester.pumpWidget(logoOf(null));

    expect(find.byType(Image), findsNothing);
  });

  testWidgets('a candidate with a logo gets their picture', (tester) async {
    await tester.pumpWidget(logoOf(url));

    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as NetworkImage).url, url.toString());
  });

  testWidgets('a logo already there sits on a white plate', (tester) async {
    await cacheNetworkImage(tester, url);

    await tester.pumpWidget(logoOf(url));

    expect(find.byType(RawImage), findsOneWidget);
    final box = tester.widget<DecoratedBox>(plate);
    expect((box.decoration as BoxDecoration).color, baroWhite);
  });

  testWidgets('no plate before the logo arrives, then the plate', (
    tester,
  ) async {
    final arrival = Completer<ImageInfo>();
    logoOnItsWay(tester, arrival);

    await tester.pumpWidget(logoOf(url));
    expect(plate, findsNothing);

    final image = await tester.runAsync(() => createTestImage(cache: false));
    arrival.complete(ImageInfo(image: image!));
    await tester.pump();

    expect(find.byType(RawImage), findsOneWidget);
    final box = tester.widget<DecoratedBox>(plate);
    expect((box.decoration as BoxDecoration).color, baroWhite);
  });

  testWidgets('a broken logo leaves the box empty', (tester) async {
    await tester.pumpWidget(logoOf(url));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(RawImage), findsNothing);
    expect(plate, findsNothing);
  });

  testWidgets('a screen reader skips the logo, the party is written', (
    tester,
  ) async {
    await cacheNetworkImage(tester, url);

    await tester.pumpWidget(logoOf(url));

    expect(
      tester.getSemantics(find.byType(RawImage)),
      isSemantics(isImage: false),
    );
  });
}
