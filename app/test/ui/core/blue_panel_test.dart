import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/fixtures.dart';

void main() {
  Widget screen(Widget child) => themed(Scaffold(body: child));

  /// The panel at the top of a phone whose system bars take [padding].
  Widget onPhone(Widget panel, EdgeInsets padding) {
    return themed(
      MediaQuery(
        data: MediaQueryData(padding: padding),
        child: Align(alignment: Alignment.topCenter, child: panel),
      ),
    );
  }

  group('BluePanel on a wide screen', () {
    void wide(WidgetTester tester, double width) {
      tester.view
        ..physicalSize = Size(width, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    Finder blue() {
      return find.descendant(
        of: find.byType(BluePanel),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox &&
              widget.decoration is BoxDecoration &&
              (widget.decoration as BoxDecoration).color == baroBlue,
        ),
      );
    }

    Widget inColumn() {
      return screen(
        const PageColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [BluePanel(child: Text('Devant'))],
          ),
        ),
      );
    }

    testWidgets('its blue runs to the edges of the screen', (tester) async {
      wide(tester, 1032);
      await tester.pumpWidget(inColumn());

      expect(tester.getRect(blue()).left, 0);
      expect(tester.getRect(blue()).right, 1032);
      expect(
        tester.getRect(find.text('Devant')).left,
        greaterThanOrEqualTo((1032 - pageMaxWidth) / 2),
      );
    });

    testWidgets('across the whole screen, its content keeps to the column', (
      tester,
    ) async {
      wide(tester, 1032);
      await tester.pumpWidget(
        screen(
          const Column(
            children: [
              BluePanel(child: Text('Devant')),
            ],
          ),
        ),
      );

      expect(tester.getRect(blue()).width, 1032);
      expect(
        tester.getRect(find.text('Devant')).left,
        (1032 - pageMaxWidth) / 2 + 24,
      );
    });

    testWidgets('on a phone, its blue keeps to the panel', (tester) async {
      wide(tester, 375);
      await tester.pumpWidget(inColumn());

      expect(tester.getRect(blue()), tester.getRect(find.byType(BluePanel)));
    });
  });

  group('BluePanel', () {
    testWidgets('writes its content in white', (tester) async {
      await tester.pumpWidget(screen(const BluePanel(child: Text('Devant'))));

      final text = tester.widget<RichText>(
        find.descendant(
          of: find.byType(BluePanel),
          matching: find.byType(RichText),
        ),
      );
      expect(text.text.style?.color, baroWhite);
    });

    testWidgets('draws its backdrop under the content, cut to its shape', (
      tester,
    ) async {
      await tester.pumpWidget(
        screen(const BluePanel(backdrop: Text('Fond'), child: Text('Devant'))),
      );

      expect(find.text('Devant'), findsOneWidget);
      expect(
        find.ancestor(of: find.text('Fond'), matching: find.byType(ClipRRect)),
        findsOneWidget,
      );
      final stack = tester.widget<Stack>(
        find
            .ancestor(of: find.text('Devant'), matching: find.byType(Stack))
            .first,
      );
      expect(stack.children.first, isA<Positioned>());
    });

    testWidgets('has no backdrop unless given one', (tester) async {
      await tester.pumpWidget(screen(const BluePanel(child: Text('Devant'))));

      expect(find.text('Devant'), findsOneWidget);
      expect(find.byType(ClipRRect), findsNothing);
    });

    testWidgets('keeps clear of the status bar, not of the bottom bar', (
      tester,
    ) async {
      const panel = BluePanel(child: Text('Devant'));
      Future<double> heightWith(EdgeInsets padding) async {
        await tester.pumpWidget(onPhone(panel, padding));
        return tester.getSize(find.byType(BluePanel)).height;
      }

      final bare = await heightWith(EdgeInsets.zero);

      expect(
        await heightWith(const EdgeInsets.only(top: 40)),
        greaterThan(bare),
      );
      expect(await heightWith(const EdgeInsets.only(bottom: 40)), bare);
    });
  });

  group('StatusBarShield', () {
    testWidgets('covers the status bar in blue, over its screen', (
      tester,
    ) async {
      await tester.pumpWidget(
        onPhone(
          const StatusBarShield(child: Text('Écran')),
          const EdgeInsets.only(top: 44),
        ),
      );

      expect(find.text('Écran'), findsOneWidget);
      final shield = find.byWidgetPredicate(
        (widget) => widget is ColoredBox && widget.color == baroBlue,
      );
      expect(tester.getSize(shield).height, 44);
    });
  });

  group('TitlePanel', () {
    Widget opened(TitlePanel panel) {
      return themed(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) => Scaffold(body: panel),
              ),
            ),
            child: const Text('Ouvrir'),
          ),
        ),
      );
    }

    testWidgets('shows its title and its subtitle', (tester) async {
      await tester.pumpWidget(
        screen(const TitlePanel(title: 'Titre', subtitle: 'Sous-titre')),
      );

      expect(find.text('Titre'), findsOneWidget);
      expect(find.text('Sous-titre'), findsOneWidget);
    });

    testWidgets('goes back, unless told otherwise', (tester) async {
      await tester.pumpWidget(opened(const TitlePanel(title: 'Titre')));
      await tester.tap(find.text('Ouvrir'));
      await tester.pumpAndSettle();
      expect(find.text('Titre'), findsOneWidget);

      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();

      expect(find.text('Titre'), findsNothing);
      expect(find.text('Ouvrir'), findsOneWidget);
    });

    testWidgets('a tab has no way back', (tester) async {
      await tester.pumpWidget(
        screen(const TitlePanel(title: 'Titre', canGoBack: false)),
      );

      expect(find.text('Titre'), findsOneWidget);
      expect(find.byTooltip('Retour'), findsNothing);
    });

    testWidgets('what follows the title sits on its right', (tester) async {
      await tester.pumpWidget(
        screen(
          const TitlePanel(
            title: 'Titre',
            canGoBack: false,
            trailing: Text('Suite'),
          ),
        ),
      );

      expect(
        tester.getTopLeft(find.text('Suite')).dx,
        greaterThan(tester.getTopRight(find.text('Titre')).dx),
      );
    });
  });
}
