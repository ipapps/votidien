import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:votidien/ui/core/party_logo.dart';
import 'package:votidien/ui/core/portrait.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/candidates/views/candidate_header.dart';

import '../../../../helpers/fake_link_launcher.dart';
import '../../../../helpers/fixtures.dart';

void main() {
  Future<void> pumpHeader(WidgetTester tester) async {
    await tester.pumpWidget(
      themed(Scaffold(body: CandidateHeader(candidate: alix))),
    );
  }

  testWidgets('shows the photo, the name on two lines, the party and logo', (
    tester,
  ) async {
    await pumpHeader(tester);

    expect(find.byType(Portrait), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Alix')).dy,
      lessThan(tester.getTopLeft(find.text('Moreau')).dy),
    );
    expect(find.text('Parti alix'), findsOneWidget);
    expect(find.byType(PartyLogo), findsOneWidget);
  });

  testWidgets('the back button leaves the sheet', (tester) async {
    await tester.pumpWidget(
      themed(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) => Scaffold(
                  body: CandidateHeader(candidate: alix),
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
    expect(find.byType(CandidateHeader), findsOneWidget);

    await tester.tap(find.byTooltip('Retour'));
    await tester.pumpAndSettle();

    expect(find.byType(CandidateHeader), findsNothing);
    expect(find.text('Ouvrir'), findsOneWidget);
  });

  testWidgets('the programme opens in the browser', (tester) async {
    final launcher = FakeLinkLauncher();
    UrlLauncherPlatform.instance = launcher;
    await pumpHeader(tester);

    await tester.tap(find.text('Voir son programme'));
    await tester.pump();

    expect(launcher.opened, 'https://example.org/alix');
    expect(launcher.mode, PreferredLaunchMode.externalApplication);
  });

  testWidgets('the programme is only outlined, in white on the blue', (
    tester,
  ) async {
    await pumpHeader(tester);

    expect(find.byType(OutlinedButton), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    final label = tester.renderObject<RenderParagraph>(
      find.text('Voir son programme'),
    );
    expect(label.text.style?.color, baroWhite);
  });
}
