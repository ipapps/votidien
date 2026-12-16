import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/fixtures.dart';

void main() {
  Widget screen(Widget child) => themed(Scaffold(body: child));

  testWidgets('the loading view turns', (tester) async {
    await tester.pumpWidget(screen(const LoadingView()));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  group('MessageView', () {
    testWidgets('says its title and its message', (tester) async {
      await tester.pumpWidget(
        screen(const MessageView(title: 'Titre', message: 'Texte')),
      );

      expect(find.text('Titre'), findsOneWidget);
      expect(find.text('Texte'), findsOneWidget);
      expect(find.byType(BaroButton), findsNothing);
    });

    testWidgets('offers its way out', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        screen(
          MessageView(
            title: 'Titre',
            message: 'Texte',
            actionLabel: 'Sortir',
            onAction: () => tapped += 1,
          ),
        ),
      );

      await tester.tap(find.text('Sortir'));

      expect(tapped, 1);
    });
  });

  testWidgets('an unreachable file offers to try again', (tester) async {
    var retried = 0;
    await tester.pumpWidget(screen(UnavailableView(onRetry: () => retried++)));

    expect(find.text('Indisponible'), findsOneWidget);
    expect(find.textContaining('fini'), findsNothing);
    expect(find.textContaining('terminé'), findsNothing);

    await tester.tap(find.text('Réessayer'));

    expect(retried, 1);
  });

  testWidgets('the silence says which tabs stay open', (tester) async {
    await tester.pumpWidget(screen(const SilenceView()));

    expect(find.text('Silence'), findsOneWidget);
    expect(
      find.textContaining(
        'Les onglets Candidats et Tendances restent ouverts.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('historique'), findsNothing);
    expect(find.byType(BaroButton), findsNothing);
  });

  testWidgets('a page keeps one readable column on a wide screen', (
    tester,
  ) async {
    const content = Key('content');
    await tester.pumpWidget(
      screen(
        const PageColumn(
          child: SizedBox(key: content, width: double.infinity),
        ),
      ),
    );

    final column = tester.getSize(find.byKey(content)).width;
    expect(column, lessThan(tester.getSize(find.byType(Scaffold)).width));
    expect(column, pageMaxWidth);
  });

  testWidgets('a section title says its title', (tester) async {
    await tester.pumpWidget(screen(const SectionTitle('Section')));

    expect(find.text('Section'), findsOneWidget);
  });

  group('TextLink', () {
    testWidgets('reacts to a tap', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        screen(TextLink(label: 'Lien', onTap: () => tapped = true)),
      );

      await tester.tap(find.text('Lien'));

      expect(tapped, isTrue);
    });

    testWidgets('is a button for a screen reader', (tester) async {
      await tester.pumpWidget(screen(TextLink(label: 'Lien', onTap: () {})));

      expect(
        tester.getSemantics(find.bySemanticsLabel('Lien')),
        isSemantics(label: 'Lien', isButton: true),
      );
    });
  });
}
