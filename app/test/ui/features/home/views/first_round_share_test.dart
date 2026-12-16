import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/bar_race.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/features/home/views/first_round_share.dart';

import '../../../../helpers/fixtures.dart';

const frame = RaceFrame(
  day: '2027-01-12',
  shares: {'alix': 153, 'basile': 121, 'camille': 92},
  blank: 300,
);

void main() {
  test('the text names the first two candidates and links to the app', () {
    expect(
      firstRoundShareText(frame, candidatesById),
      '1er tour du mardi 12 janvier sur Votidien : '
      'Alix Moreau ${percentText(153)}, Basile Renard ${percentText(121)}. '
      "Et toi, tu votes pour qui ? C'est chaque jour, ici : "
      'https://votidien.ipapps.dev/app',
    );
  });

  test('a tie goes to the oldest, as on the server', () {
    const tied = RaceFrame(
      day: '2027-01-12',
      shares: {'alix': 200, 'basile': 200, 'camille': 200},
      votes: {'alix': 2, 'basile': 2, 'camille': 2},
    );
    final elder = candidate(
      'camille',
      name: 'Camille Aubert',
      birthDate: DateTime(1951, 8, 19),
    );

    expect(
      firstRoundShareText(tied, {...candidatesById, 'camille': elder}),
      contains('Camille Aubert ${percentText(200)}, Alix Moreau'),
    );
  });

  test('at the same age, a tie goes to the name', () {
    const tied = RaceFrame(
      day: '2027-01-12',
      shares: {'camille': 200, 'basile': 200, 'alix': 100},
    );

    expect(
      firstRoundShareText(tied, candidatesById),
      contains('Basile Renard ${percentText(200)}, Camille Aubert'),
    );
  });

  testWidgets('the icon sends the card and the text', (tester) async {
    Widget? capturedCard;
    double? capturedWidth;
    List<Uri>? capturedImages;
    Uint8List? sentImage;
    String? sentText;
    Future<Uint8List?> capture(
      BuildContext context, {
      required Widget card,
      required double width,
      Iterable<Uri> images = const [],
    }) async {
      capturedCard = card;
      capturedWidth = width;
      capturedImages = images.toList();
      return Uint8List.fromList([1, 2, 3]);
    }

    await tester.pumpWidget(
      themed(
        Scaffold(
          body: FirstRoundShareButton(
            frame: frame,
            candidates: candidatesById,
            capture: capture,
            send: (image, text) async {
              sentImage = image;
              sentText = text;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Partager le 1er tour'));
    await tester.pump();

    expect(capturedCard, isA<FirstRoundCard>());
    expect(capturedWidth, 440);
    expect(capturedImages, [alix.photoUrl, basile.photoUrl, camille.photoUrl]);
    expect(sentImage, [1, 2, 3]);
    expect(sentText, firstRoundShareText(frame, candidatesById));
  });

  testWidgets('nothing is sent when the picture could not be made', (
    tester,
  ) async {
    var sent = false;
    Future<Uint8List?> capture(
      BuildContext context, {
      required Widget card,
      required double width,
      Iterable<Uri> images = const [],
    }) async => null;

    await tester.pumpWidget(
      themed(
        Scaffold(
          body: FirstRoundShareButton(
            frame: frame,
            candidates: candidatesById,
            capture: capture,
            send: (image, text) async => sent = true,
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Partager le 1er tour'));
    await tester.pump();

    expect(sent, isFalse);
  });

  group('while the picture is made', () {
    late Completer<Uint8List?> picture;
    late int captures;
    late int sent;

    Future<void> pumpButton(
      WidgetTester tester, {
      Future<void> Function()? onSend,
    }) {
      // Made inside the test, so that its answer runs in the time of the test.
      picture = Completer();
      return tester.pumpWidget(
        themed(
          Scaffold(
            body: FirstRoundShareButton(
              frame: frame,
              candidates: candidatesById,
              capture:
                  (
                    context, {
                    required card,
                    required width,
                    images = const [],
                  }) {
                    captures++;
                    return picture.future;
                  },
              send: (image, text) async {
                sent++;
                await onSend?.call();
              },
            ),
          ),
        ),
      );
    }

    setUp(() {
      captures = 0;
      sent = 0;
    });

    testWidgets('a wheel turns, and more taps start nothing', (tester) async {
      await pumpButton(tester);

      await tester.tap(find.byTooltip('Partager le 1er tour'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byTooltip('Partager le 1er tour'));
      await tester.pump();
      expect(captures, 1);

      picture.complete(Uint8List.fromList([1]));
      await tester.pump();
      expect(sent, 1);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.tap(find.byTooltip('Partager le 1er tour'));
      await tester.pump();
      expect(captures, 2);
    });

    testWidgets('a sheet that cannot open leaves the icon ready', (
      tester,
    ) async {
      await pumpButton(
        tester,
        onSend: () async => throw PlatformException(code: 'busy'),
      );

      await tester.tap(find.byTooltip('Partager le 1er tour'));
      picture.complete(Uint8List.fromList([1]));
      await tester.pump();
      await tester.pump();

      expect(sent, 1);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        tester.widget<IconButton>(find.byType(IconButton)).onPressed,
        isNotNull,
      );
    });
  });

  testWidgets('the card holds the race of the evening and the link', (
    tester,
  ) async {
    await tester.pumpWidget(
      themed(
        SingleChildScrollView(
          child: FirstRoundCard(frame: frame, candidates: candidatesById),
        ),
      ),
    );

    expect(find.text('Votidien'), findsOneWidget);
    expect(find.text('1er tour'), findsOneWidget);
    expect(find.text('mardi 12 janvier'), findsOneWidget);
    expect(find.byType(BarRace), findsOneWidget);
    expect(find.text('Vote blanc'), findsOneWidget);
    expect(find.text('Et toi, tu votes pour qui ?'), findsOneWidget);
    expect(find.text('votidien.ipapps.dev/app'), findsOneWidget);
  });
}
