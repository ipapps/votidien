import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/candidate_row.dart';
import 'package:votidien/ui/core/countdown.dart';
import 'package:votidien/ui/core/dashed_line.dart';
import 'package:votidien/ui/core/party_logo.dart';
import 'package:votidien/ui/core/pills.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/resume_listener.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/cached_image.dart';
import '../../helpers/fixtures.dart';

void main() {
  Widget screen(Widget child) => themed(Scaffold(body: child));

  group('Portrait', () {
    testWidgets('a photo that cannot load keeps the same size', (
      tester,
    ) async {
      await tester.pumpWidget(screen(Portrait(candidate: alix, size: 60)));
      await tester.pumpAndSettle();

      expect(find.text('AM'), findsOneWidget);
      expect(tester.getSize(find.byType(Portrait)), const Size.square(60));
    });

    testWidgets('a broken photo falls back on the initials', (tester) async {
      final person = candidate(
        'zoe',
        name: 'Zoé  de la Tour',
        photoUrl: Uri.parse('https://cdn.test/photo.png'),
      );

      await tester.pumpWidget(screen(Portrait(candidate: person, size: 60)));
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsOneWidget);
      expect(find.text('ZD'), findsOneWidget);
    });
  });

  group('PartyLogo', () {
    testWidgets('a candidate without a logo keeps the same box', (
      tester,
    ) async {
      await tester.pumpWidget(screen(PartyLogo(candidate: alix)));

      expect(find.byType(Image), findsNothing);
      expect(tester.getSize(find.byType(PartyLogo)), const Size(131.6, 28));
    });

    testWidgets('a broken logo leaves the box empty', (tester) async {
      final person = candidate(
        'zoe',
        logoUrl: Uri.parse('https://cdn.test/logo.png'),
      );

      await tester.pumpWidget(
        screen(PartyLogo(candidate: person, height: 40)),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(PartyLogo)), const Size(188, 40));
    });

    testWidgets('a logo that arrived sits on a white plate', (tester) async {
      final url = Uri.parse('https://cdn.test/logo.png');
      await cacheNetworkImage(tester, url);

      await tester.pumpWidget(
        screen(PartyLogo(candidate: candidate('zoe', logoUrl: url))),
      );

      final plate = tester.widget<DecoratedBox>(
        find.ancestor(
          of: find.byType(RawImage),
          matching: find.byType(DecoratedBox),
        ),
      );
      expect((plate.decoration as BoxDecoration).color, baroWhite);
    });
  });

  group('CandidateRow', () {
    testWidgets('shows the name, the party and what follows', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        screen(
          CandidateRow(
            candidate: alix,
            trailing: const Text('52 %'),
            onTap: () => tapped = true,
          ),
        ),
      );

      expect(find.text('Alix Moreau'), findsOneWidget);
      expect(find.text('Parti alix'), findsOneWidget);
      expect(find.text('52 %'), findsOneWidget);

      await tester.tap(find.text('Alix Moreau'));
      expect(tapped, isTrue);
    });
  });

  group('BaroButton', () {
    testWidgets('calls back', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        screen(BaroButton(label: 'Go', onPressed: () => tapped = true)),
      );

      await tester.tap(find.text('Go'));

      expect(tapped, isTrue);
    });

    testWidgets('inverted, it is white', (tester) async {
      await tester.pumpWidget(
        screen(BaroButton(label: 'Go', inverted: true, onPressed: () {})),
      );

      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      final background = button.style?.backgroundColor?.resolve({});
      expect(background, baroWhite);
    });

    testWidgets('a brand dresses it in its own colors', (tester) async {
      final grey = Colors.grey.shade400;
      await tester.pumpWidget(
        screen(
          BaroButton(
            label: 'Go',
            brand: BrandColors(fill: baroWhite, text: baroRed, stroke: grey),
            onPressed: () {},
          ),
        ),
      );

      final style = tester
          .widget<FilledButton>(find.byType(FilledButton))
          .style;
      expect(style?.backgroundColor?.resolve({}), baroWhite);
      expect(style?.foregroundColor?.resolve({}), baroRed);
      expect(style?.side?.resolve({}), BorderSide(color: grey));
    });

    testWidgets('live, it is red, on white as on blue', (tester) async {
      for (final inverted in [false, true]) {
        await tester.pumpWidget(
          screen(
            BaroButton(
              label: 'Go',
              live: true,
              inverted: inverted,
              onPressed: () {},
            ),
          ),
        );

        final button = tester.widget<FilledButton>(find.byType(FilledButton));
        expect(button.style?.backgroundColor?.resolve({}), baroRed);
        expect(button.style?.foregroundColor?.resolve({}), baroWhite);
      }
    });

    testWidgets('secondary, it is only outlined', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        screen(
          BaroButton(
            label: 'Go',
            secondary: true,
            onPressed: () => tapped = true,
          ),
        ),
      );

      expect(find.byType(FilledButton), findsNothing);
      final button = tester.widget<OutlinedButton>(
        find.byType(OutlinedButton),
      );
      expect(button.style?.side?.resolve({})?.color, baroBlue);

      await tester.tap(find.text('Go'));
      expect(tapped, isTrue);
    });
  });

  group('StatusBarShield', () {
    testWidgets('covers the status bar in blue', (tester) async {
      await tester.pumpWidget(
        themed(
          const MediaQuery(
            data: MediaQueryData(padding: EdgeInsets.only(top: 44)),
            child: StatusBarShield(child: SizedBox.expand()),
          ),
        ),
      );

      final shield = find.byWidgetPredicate(
        (widget) => widget is ColoredBox && widget.color == baroBlue,
      );
      expect(tester.getSize(shield).height, 44);
    });
  });

  group('BluePanel', () {
    testWidgets('draws its backdrop under the content, cut to its shape', (
      tester,
    ) async {
      await tester.pumpWidget(
        screen(
          const BluePanel(
            backdrop: Text('Fond'),
            child: Text('Devant'),
          ),
        ),
      );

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

      expect(find.byType(ClipRRect), findsNothing);
    });
  });

  group('TitlePanel', () {
    testWidgets('goes back', (tester) async {
      await tester.pumpWidget(
        themed(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (context) => const Scaffold(
                    body: TitlePanel(title: 'Titre', subtitle: 'Sous-titre'),
                  ),
                ),
              ),
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Ouvrir'));
      await tester.pumpAndSettle();
      expect(find.text('Sous-titre'), findsOneWidget);

      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();

      expect(find.text('Ouvrir'), findsOneWidget);
    });

    testWidgets('a tab has no way back', (tester) async {
      await tester.pumpWidget(
        screen(const TitlePanel(title: 'Titre', canGoBack: false)),
      );

      expect(find.byTooltip('Retour'), findsNothing);
    });
  });

  group('StatusPill', () {
    testWidgets('a live round has a dot', (tester) async {
      await tester.pumpWidget(
        screen(const StatusPill(label: 'En cours', live: true)),
      );

      expect(find.byType(DecoratedBox), findsNWidgets(2));
    });

    testWidgets('a closed vote has none', (tester) async {
      await tester.pumpWidget(screen(const StatusPill(label: 'Fermé')));

      expect(find.byType(DecoratedBox), findsOneWidget);
    });
  });

  group('MessageView', () {
    testWidgets('without an action, shows no button', (tester) async {
      await tester.pumpWidget(
        screen(const MessageView(title: 'Titre', message: 'Texte')),
      );

      expect(find.byType(BaroButton), findsNothing);
    });

    testWidgets('an unreachable file never says it is over', (tester) async {
      await tester.pumpWidget(screen(UnavailableView(onRetry: () {})));

      expect(find.text('Indisponible'), findsOneWidget);
      expect(find.textContaining('fini'), findsNothing);
      expect(find.textContaining('terminé'), findsNothing);
    });
  });

  testWidgets('the silence says which tabs stay open', (tester) async {
    await tester.pumpWidget(screen(SilenceView(key: UniqueKey())));

    expect(find.text('Silence'), findsOneWidget);
    expect(
      find.textContaining(
        'Les onglets Candidats et Tendances restent ouverts.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('historique'), findsNothing);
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
  });

  group('Countdown', () {
    testWidgets('counts down every second', (tester) async {
      var now = DateTime(2027);
      await tester.pumpWidget(
        screen(
          Countdown(
            deadline: DateTime(2027, 1, 1, 0, 1),
            style: const TextStyle(),
            now: () => now,
          ),
        ),
      );
      expect(find.bySemanticsLabel('00:01:00'), findsOneWidget);

      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(find.bySemanticsLabel('00:00:59'), findsOneWidget);
    });

    testWidgets('stops its timer with the screen', (tester) async {
      await tester.pumpWidget(
        screen(
          Countdown(deadline: DateTime(2027), style: const TextStyle()),
        ),
      );

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));

      expect(tester.takeException(), isNull);
    });
  });

  group('ResumeListener', () {
    testWidgets('calls back when its screen shows again', (tester) async {
      var resumed = 0;
      Widget shown({required bool enabled}) => TickerMode(
        enabled: enabled,
        child: ResumeListener(
          onResume: () => resumed += 1,
          child: const SizedBox(),
        ),
      );

      await tester.pumpWidget(shown(enabled: true));
      await tester.pumpWidget(shown(enabled: false));
      expect(resumed, 0);

      await tester.pumpWidget(shown(enabled: true));
      expect(resumed, 1);
    });

    testWidgets('calls back when the app returns', (tester) async {
      var resumed = 0;
      await tester.pumpWidget(
        ResumeListener(
          onResume: () => resumed += 1,
          child: const SizedBox(),
        ),
      );

      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      expect(resumed, 1);
    });

    testWidgets('stops listening with the screen', (tester) async {
      var resumed = 0;
      await tester.pumpWidget(
        ResumeListener(
          onResume: () => resumed += 1,
          child: const SizedBox(),
        ),
      );
      await tester.pumpWidget(const SizedBox());

      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      expect(resumed, 0);
    });
  });

  testWidgets('a dashed line spans the width, and is never painted again', (
    tester,
  ) async {
    await tester.pumpWidget(screen(const DashedLine()));

    final painter = tester
        .widget<CustomPaint>(
          find.descendant(
            of: find.byType(DashedLine),
            matching: find.byType(CustomPaint),
          ),
        )
        .painter!;
    expect(tester.getSize(find.byType(DashedLine)).width, 800);
    expect(painter.shouldRepaint(painter), isFalse);
  });

  test('the switch of the theme follows its state', () {
    final track = buildTheme().switchTheme.trackColor!;

    expect(track.resolve({WidgetState.selected}), baroBlue);
    expect(track.resolve({}), baroOff);
  });
}
