import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/portrait.dart';

import '../../helpers/cached_image.dart';
import '../../helpers/fixtures.dart';

void main() {
  Widget screen(Widget child) => themed(Scaffold(body: Center(child: child)));

  group('Portrait', () {
    testWidgets('a photo that cannot load shows the initials', (tester) async {
      await tester.pumpWidget(screen(Portrait(candidate: alix, size: 60)));
      await tester.pumpAndSettle();

      expect(find.text('AM'), findsOneWidget);
      expect(tester.getSize(find.byType(Portrait)), const Size.square(60));
    });

    testWidgets('the initials keep their size with large text', (
      tester,
    ) async {
      await tester.pumpWidget(screen(Portrait(candidate: alix, size: 60)));
      await tester.pumpAndSettle();
      final normal = tester.getSize(find.text('AM'));

      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(screen(Portrait(candidate: alix, size: 60)));
      await tester.pumpAndSettle();

      expect(tester.getSize(find.text('AM')), normal);
    });

    testWidgets('the initials take two words, in capitals', (tester) async {
      final person = candidate('zoe', name: 'zoé  de la tour');

      await tester.pumpWidget(screen(Portrait(candidate: person, size: 60)));
      await tester.pumpAndSettle();

      expect(find.text('ZD'), findsOneWidget);
    });

    testWidgets('the initials are silent for a screen reader', (tester) async {
      await tester.pumpWidget(screen(Portrait(candidate: alix, size: 60)));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('AM'), findsNothing);
    });

    testWidgets('a photo that arrived is silent for a screen reader', (
      tester,
    ) async {
      await cacheNetworkImage(tester, alix.photoUrl);

      await tester.pumpWidget(screen(Portrait(candidate: alix, size: 60)));

      expect(find.byType(RawImage), findsOneWidget);
      expect(find.text('AM'), findsNothing);
      expect(
        tester.getSemantics(find.byType(RawImage)),
        isNot(isSemantics(isImage: true)),
      );
    });
  });

  group('PortraitPanel', () {
    testWidgets('a photo that cannot load shows the initials', (tester) async {
      await tester.pumpWidget(
        screen(
          SizedBox.square(
            dimension: 200,
            child: PortraitPanel(candidate: basile),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('BR'), findsOneWidget);
    });

    testWidgets('a photo that arrived is silent for a screen reader', (
      tester,
    ) async {
      await cacheNetworkImage(tester, basile.photoUrl);

      await tester.pumpWidget(
        screen(
          SizedBox.square(
            dimension: 200,
            child: PortraitPanel(candidate: basile),
          ),
        ),
      );

      expect(find.byType(RawImage), findsOneWidget);
      expect(find.text('BR'), findsNothing);
      expect(
        tester.getSemantics(find.byType(RawImage)),
        isNot(isSemantics(isImage: true)),
      );
    });
  });
}
