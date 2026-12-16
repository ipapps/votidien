import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/core/share_icon.dart';
import 'package:votidien/ui/core/theme.dart';

import '../../helpers/fixtures.dart';

void main() {
  late Completer<void> sharing;
  late int shares;

  Future<void> pumpIcon(WidgetTester tester, {Object? failure}) {
    // Made inside the test, so that its answer runs in the time of the test.
    sharing = Completer();
    shares = 0;
    return tester.pumpWidget(
      themed(
        Scaffold(
          body: ShareIcon(
            tooltip: 'Partager',
            onShare: () async {
              shares++;
              await sharing.future;
              if (failure case final Exception failure) throw failure;
            },
          ),
        ),
      ),
    );
  }

  testWidgets('shows the share icon of the phone, in blue', (tester) async {
    await pumpIcon(tester);

    final button = tester.widget<IconButton>(find.byType(IconButton));
    expect(button.tooltip, 'Partager');
    expect(button.color, baroBlue);
    expect(find.byIcon(Icons.adaptive.share), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('a wheel turns while sharing, and taps start nothing', (
    tester,
  ) async {
    await pumpIcon(tester);

    await tester.tap(find.byTooltip('Partager'));
    await tester.pump();
    final wheel = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(wheel.color, baroBlue);
    expect(find.byIcon(Icons.adaptive.share), findsNothing);
    expect(
      tester.widget<IconButton>(find.byType(IconButton)).onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('Partager'));
    await tester.pump();
    expect(shares, 1);

    sharing.complete();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(find.byTooltip('Partager'));
    await tester.pump();
    expect(shares, 2);
  });

  testWidgets('a share that fails leaves the icon ready', (tester) async {
    await pumpIcon(tester, failure: PlatformException(code: 'busy'));

    await tester.tap(find.byTooltip('Partager'));
    await tester.pump();
    sharing.complete();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.adaptive.share), findsOneWidget);
    expect(
      tester.widget<IconButton>(find.byType(IconButton)).onPressed,
      isNotNull,
    );
  });

  testWidgets('a screen closed during a share breaks nothing', (
    tester,
  ) async {
    await pumpIcon(tester);

    await tester.tap(find.byTooltip('Partager'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    sharing.complete();
    await tester.pump();

    expect(tester.takeException(), isNull);
  });
}
