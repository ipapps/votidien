import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/vote/views/renewal_choice.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  const label = 'Reconduire pendant 7 jours';

  late List<bool> changes;

  setUp(() => changes = []);

  Future<void> pumpChoice(
    WidgetTester tester, {
    required bool renew,
    bool frozen = false,
    bool keeps = false,
  }) async {
    await tester.pumpWidget(
      themed(
        Scaffold(
          body: RenewalChoice(
            renew: renew,
            keeps: keeps,
            onChanged: frozen ? null : changes.add,
          ),
        ),
      ),
    );
  }

  testWidgets('the switch shows the renewal, off or on', (tester) async {
    await pumpChoice(tester, renew: false);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

    await pumpChoice(tester, renew: true);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
  });

  testWidgets('the switch outline is red when on, grey when off', (
    tester,
  ) async {
    await pumpChoice(tester, renew: false);

    final outline = tester
        .widget<Switch>(find.byType(Switch))
        .trackOutlineColor;
    expect(outline?.resolve({WidgetState.selected}), baroRed);
    expect(outline?.resolve({}), baroLine);
  });

  testWidgets('the switch turns the renewal on', (tester) async {
    await pumpChoice(tester, renew: false);

    await tester.tap(find.byType(Switch));

    expect(changes, [true]);
  });

  testWidgets('the switch turns the renewal off', (tester) async {
    await pumpChoice(tester, renew: true);

    await tester.tap(find.byType(Switch));

    expect(changes, [false]);
  });

  testWidgets('its name turns the renewal on', (tester) async {
    await pumpChoice(tester, renew: false);

    await tester.tap(find.text(label));

    expect(changes, [true]);
  });

  testWidgets('its name turns the renewal off', (tester) async {
    await pumpChoice(tester, renew: true);

    await tester.tap(find.text(label));

    expect(changes, [false]);
  });

  testWidgets('nothing moves while the vote leaves', (tester) async {
    await pumpChoice(tester, renew: false, frozen: true);

    await tester.tap(find.byType(Switch));
    await tester.tap(find.text(label));

    expect(changes, isEmpty);
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
  });

  testWidgets('a screen reader hears what the switch does, once', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpChoice(tester, renew: true);

    expect(
      tester.getSemantics(find.byType(Switch)),
      isSemantics(label: label, hasToggledState: true, isToggled: true),
    );
    expect(find.bySemanticsLabel(label), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the "i" explains the renewal, until it is understood', (
    tester,
  ) async {
    await pumpChoice(tester, renew: false);

    await tester.tap(find.byTooltip('Comment marche la reconduction'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Vote reconduit'), findsOneWidget);
    expect(find.textContaining('compté à la fin du tour'), findsOneWidget);
    expect(find.textContaining('changer de vote chaque jour'), findsOneWidget);
    expect(find.textContaining('Au 2nd tour, il compte'), findsOneWidget);
    expect(
      find.text(
        'Au 2nd tour, une reconduction en cours garde son candidat : '
        'voter la prolonge de 7\u{00A0}jours.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text("J'ai compris"));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(changes, isEmpty);
  });

  testWidgets('in the duel, a running renewal is kept', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpChoice(tester, renew: true, keeps: true);

    expect(find.text('Garder ma reconduction'), findsOneWidget);
    expect(find.text(label), findsNothing);
    expect(
      tester.getSemantics(find.byType(Switch)),
      isSemantics(
        label: 'Garder ma reconduction',
        hasToggledState: true,
        isToggled: true,
      ),
    );
    semantics.dispose();
  });
}
