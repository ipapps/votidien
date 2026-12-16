import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:votidien/ui/core/web_closed_view.dart';

import '../../helpers/fake_link_launcher.dart';
import '../../helpers/fixtures.dart';

void main() {
  testWidgets('says the vote is closed on the web, and open in the app', (
    tester,
  ) async {
    await tester.pumpWidget(themed(const Scaffold(body: WebClosedView())));

    expect(find.text('Vote fermé'), findsOneWidget);
    expect(find.textContaining(webClosedText), findsOneWidget);
    expect(find.textContaining('reste ouverte'), findsOneWidget);
  });

  testWidgets('its button leads to the stores', (tester) async {
    final launcher = FakeLinkLauncher();
    UrlLauncherPlatform.instance = launcher;
    await tester.pumpWidget(themed(const Scaffold(body: WebClosedView())));

    await tester.tap(find.text("Voter dans l'application"));
    await tester.pump();

    expect(launcher.opened, Uri.base.resolve('/app').toString());
    expect(launcher.mode, PreferredLaunchMode.externalApplication);
  });
}
