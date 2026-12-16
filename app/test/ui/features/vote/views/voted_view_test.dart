import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/ui/core/ballot_ceremony.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/vote/views/voted_view.dart';

import '../../../../helpers/fixtures.dart';
import '../../../../helpers/routed.dart';

void main() {
  Future<void> pumpVoted(
    WidgetTester tester, {
    String? ballotName = 'Alix Moreau',
    bool renewing = false,
    bool extendsRenewal = false,
    bool offersReminders = false,
    VoidCallback? onReminders,
  }) async {
    await tester.pumpWidget(
      themed(
        VotedView(
          closesAt: '18:00',
          ballotName: ballotName,
          renewing: renewing,
          extendsRenewal: extendsRenewal,
          offersReminders: offersReminders,
          onReminders: onReminders ?? () {},
        ),
      ),
    );
  }

  ButtonStyle? filledStyle(WidgetTester tester, String label) {
    return tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, label))
        .style;
  }

  testWidgets('the ballot bears the name, then the results hour', (
    tester,
  ) async {
    await pumpVoted(tester);

    final ceremony = tester.widget<BallotCeremony>(
      find.byType(BallotCeremony),
    );
    expect(ceremony.name, 'Alix Moreau');
    expect(find.text('Résultats à 18h'), findsOneWidget);
  });

  testWidgets('a blank vote leaves the ballot blank', (tester) async {
    await pumpVoted(tester, ballotName: null);

    final ceremony = tester.widget<BallotCeremony>(
      find.byType(BallotCeremony),
    );
    expect(ceremony.name, isNull);
  });

  testWidgets('the whole screen is blue, under a light status bar', (
    tester,
  ) async {
    await pumpVoted(tester);

    final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
    );
    expect(region.value, SystemUiOverlayStyle.light);
    final ground = tester.widget<ColoredBox>(
      find
          .descendant(
            of: find.byType(VotedView),
            matching: find.byType(ColoredBox),
          )
          .first,
    );
    expect(ground.color, baroBlue);
  });

  testWidgets('a renewal is confirmed', (tester) async {
    await pumpVoted(tester, renewing: true);

    expect(
      find.text(
        'Votre vote sera reconduit pendant 7 jours. '
        'Chaque nouveau vote relance ces 7 jours.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('an extended renewal says it keeps its candidate', (
    tester,
  ) async {
    await pumpVoted(tester, renewing: true, extendsRenewal: true);

    expect(
      find.text(
        'Votre reconduction en cours est prolongée de 7 jours, '
        'avec le même candidat.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('sera reconduit'), findsNothing);
  });

  testWidgets('without a renewal, no word of it', (tester) async {
    await pumpVoted(tester);

    expect(find.textContaining('reconduit'), findsNothing);
  });

  testWidgets('reminders are offered first, full and white', (tester) async {
    var asked = 0;
    await pumpVoted(
      tester,
      offersReminders: true,
      onReminders: () => asked += 1,
    );

    const label = 'Me prévenir à chaque rendez-vous';
    expect(filledStyle(tester, label)?.backgroundColor?.resolve({}), baroWhite);
    expect(filledStyle(tester, label)?.foregroundColor?.resolve({}), baroBlue);
    final back = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, "Retour à l'accueil"),
    );
    expect(back.style?.foregroundColor?.resolve({}), baroWhite);
    expect(find.byType(FilledButton), findsOneWidget);

    await tester.tap(find.text(label));

    expect(asked, 1);
  });

  testWidgets('without reminders, the way home is the full white button', (
    tester,
  ) async {
    await pumpVoted(tester);

    expect(find.text('Me prévenir à chaque rendez-vous'), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
    const label = "Retour à l'accueil";
    expect(filledStyle(tester, label)?.backgroundColor?.resolve({}), baroWhite);
    expect(filledStyle(tester, label)?.foregroundColor?.resolve({}), baroBlue);
  });

  testWidgets('the way home leaves the screen', (tester) async {
    await tester.pumpWidget(
      routed(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => context.push('/vote'),
            child: const Text('Ouvrir'),
          ),
        ),
        extra: VotedView(
          closesAt: '18:00',
          renewing: false,
          extendsRenewal: false,
          offersReminders: false,
          onReminders: () {},
        ),
      ),
    );
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
    expect(find.byType(VotedView), findsOneWidget);

    await tester.tap(find.text("Retour à l'accueil"));
    await tester.pumpAndSettle();

    expect(find.byType(VotedView), findsNothing);
    expect(find.text('Ouvrir'), findsOneWidget);
  });
}
