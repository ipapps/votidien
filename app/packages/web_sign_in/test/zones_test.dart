import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_sign_in/zones.dart';

Widget placed(double width, Widget zone) {
  return Directionality(
    textDirection: TextDirection.ltr,
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(width: width, child: zone),
    ),
  );
}

Key? keyOf(WidgetTester tester, Type zone) {
  return tester
      .widget<KeyedSubtree>(
        find.descendant(
          of: find.byType(zone),
          matching: find.byType(KeyedSubtree),
        ),
      )
      .key;
}

void main() {
  group('Google', () {
    Widget google(String nonce) {
      return GoogleZone(
        clientId: 'client',
        nonce: nonce,
        height: 48,
        onToken: (_) {},
      );
    }

    testWidgets('takes the width of its place and the height asked', (
      tester,
    ) async {
      await tester.pumpWidget(placed(320, google('n-1')));

      expect(tester.getSize(find.byType(GoogleZone)), const Size(320, 48));
    });

    testWidgets('another nonce or another width draws another button', (
      tester,
    ) async {
      await tester.pumpWidget(placed(320, google('n-1')));
      expect(keyOf(tester, GoogleZone), const ValueKey(('n-1', 320.0)));

      await tester.pumpWidget(placed(280, google('n-2')));
      expect(keyOf(tester, GoogleZone), const ValueKey(('n-2', 280.0)));
    });
  });

  group('Turnstile', () {
    Widget turnstile(double width) {
      return placed(
        width,
        TurnstileZone(
          siteKey: 'key',
          action: 'sign-in',
          data: 'd-1',
          onTicket: (_) {},
          onFailure: () {},
        ),
      );
    }

    testWidgets('a narrow place takes the compact check', (tester) async {
      await tester.pumpWidget(turnstile(299));

      expect(tester.getSize(find.byType(TurnstileZone)).height, 140);
    });

    testWidgets('from 300 wide, the check is flat', (tester) async {
      await tester.pumpWidget(turnstile(300));

      expect(tester.getSize(find.byType(TurnstileZone)).height, 65);
    });

    testWidgets('other data draws another check', (tester) async {
      await tester.pumpWidget(turnstile(300));

      expect(keyOf(tester, TurnstileZone), const ValueKey('d-1'));
    });
  });
}
