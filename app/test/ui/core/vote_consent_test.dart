import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:votidien/ui/core/vote_consent.dart';

import '../../helpers/fake_link_launcher.dart';
import '../../helpers/fixtures.dart';

void main() {
  final erasurePage = Uri.parse('http://localhost:3000/suppression');

  Future<void> pumpConsent(WidgetTester tester, Widget consent) {
    return tester.pumpWidget(
      themed(Scaffold(body: SingleChildScrollView(child: consent))),
    );
  }

  testWidgets('in the app, it says what a vote keeps and how to erase it', (
    tester,
  ) async {
    await pumpConsent(tester, const VoteConsent());

    expect(
      find.text('Une voix par compte, par tour et par jour'),
      findsOneWidget,
    );
    expect(find.textContaining('avec Google ou Apple'), findsOneWidget);
    expect(find.textContaining('ni e-mail, ni nom'), findsOneWidget);
    expect(find.textContaining('ceo@ipapps.dev'), findsOneWidget);
    expect(find.textContaining('18 ans ou plus'), findsOneWidget);
    expect(
      find.textContaining('Vous pouvez tout effacer depuis À propos.'),
      findsOneWidget,
    );
  });

  testWidgets('in the app, neither Cloudflare nor the erasure page', (
    tester,
  ) async {
    await pumpConsent(tester, const VoteConsent());

    expect(find.textContaining('Cloudflare'), findsNothing);
    expect(find.textContaining('à tout moment'), findsNothing);
    expect(find.text('Effacer mes votes'), findsNothing);
  });

  testWidgets('on the web, it adds the check of Cloudflare', (tester) async {
    await pumpConsent(tester, VoteConsent(erasurePage: erasurePage));

    expect(
      find.text('Une voix par compte, par tour et par jour'),
      findsOneWidget,
    );
    expect(find.textContaining('Cloudflare vérifie'), findsOneWidget);
    expect(
      find.textContaining('Vous pouvez tout effacer à tout moment.'),
      findsOneWidget,
    );
    expect(find.textContaining('depuis À propos'), findsNothing);
  });

  testWidgets(
    'on the web, the erasure page of the server opens in the browser',
    (
      tester,
    ) async {
      final launcher = FakeLinkLauncher();
      UrlLauncherPlatform.instance = launcher;
      await pumpConsent(tester, VoteConsent(erasurePage: erasurePage));

      await tester.tap(find.text('Effacer mes votes'));
      await tester.pump();

      expect(launcher.opened, 'http://localhost:3000/suppression');
      expect(launcher.mode, PreferredLaunchMode.externalApplication);
    },
  );
}
