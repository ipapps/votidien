import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/about/views/settings_rows.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) {
    return tester.pumpWidget(
      themed(Scaffold(body: SingleChildScrollView(child: child))),
    );
  }

  testWidgets('a group shows its title above its rows', (tester) async {
    await pump(
      tester,
      const SettingsGroup(
        title: 'Rappels',
        rows: [Text('Un'), Text('Deux'), Text('Trois')],
      ),
    );

    expect(find.widgetWithText(SectionTitle, 'Rappels'), findsOneWidget);
    expect(find.text('Un'), findsOneWidget);
    expect(find.text('Deux'), findsOneWidget);
    expect(find.text('Trois'), findsOneWidget);
  });

  testWidgets('a line stands between two rows, never above the first', (
    tester,
  ) async {
    await pump(
      tester,
      const SettingsGroup(rows: [Text('Un'), Text('Deux'), Text('Trois')]),
    );

    expect(find.byType(Divider), findsNWidgets(2));
    final firstLine = tester.getTopLeft(find.byType(Divider).first);
    expect(firstLine.dy, greaterThan(tester.getTopLeft(find.text('Un')).dy));
  });

  testWidgets('a group of one row has no line and may have no title', (
    tester,
  ) async {
    await pump(tester, const SettingsGroup(rows: [Text('Seul')]));

    expect(find.text('Seul'), findsOneWidget);
    expect(find.byType(Divider), findsNothing);
    expect(find.byType(SectionTitle), findsNothing);
  });

  testWidgets('a row shows its words and its chevron, and calls back', (
    tester,
  ) async {
    var taps = 0;
    await pump(
      tester,
      SettingsRow(
        title: 'Se connecter',
        subtitle: 'Pour vous permettre de voter.',
        onTap: () => taps++,
      ),
    );

    expect(find.text('Se connecter'), findsOneWidget);
    expect(find.text('Pour vous permettre de voter.'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);

    await tester.tap(find.text('Se connecter'));

    expect(taps, 1);
  });

  testWidgets('a row may take its own icon and no subtitle', (tester) async {
    await pump(
      tester,
      SettingsRow(
        title: 'Partager',
        icon: Icons.ios_share,
        onTap: () {},
      ),
    );

    expect(find.text('Partager'), findsOneWidget);
    expect(find.byIcon(Icons.ios_share), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsNothing);
    expect(find.byType(Text), findsOneWidget);
  });

  testWidgets('a screen reader hears a row as a button', (tester) async {
    await pump(
      tester,
      SettingsRow(title: 'Se connecter', onTap: () {}),
    );

    expect(
      tester.getSemantics(find.text('Se connecter')),
      isSemantics(label: 'Se connecter', isButton: true),
    );
  });

  testWidgets('a switch row shows its words and its state, and flips', (
    tester,
  ) async {
    final changes = <bool>[];
    await pump(
      tester,
      SettingsSwitchRow(
        title: 'Rappel du soir',
        subtitle: 'Une notification avant la clôture.',
        value: true,
        onChanged: changes.add,
      ),
    );

    expect(find.text('Rappel du soir'), findsOneWidget);
    expect(find.text('Une notification avant la clôture.'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);

    await tester.tap(find.text('Rappel du soir'));

    expect(changes, [false]);
  });
}
