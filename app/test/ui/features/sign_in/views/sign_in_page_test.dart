import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:votidien/data/repositories/session_repository.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/provider_button.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/sign_in/bloc/sign_in_bloc.dart';
import 'package:votidien/ui/features/sign_in/views/sign_in_page.dart';

import '../../../../helpers/fixtures.dart';
import '../../../../helpers/routed.dart';

class MockSignInBloc extends MockBloc<SignInEvent, SignInState>
    implements SignInBloc {}

void main() {
  late MockSignInBloc bloc;

  const providers = [SignInProvider.apple, SignInProvider.google];

  Future<void> pumpView(WidgetTester tester, SignInState state) async {
    when(() => bloc.state).thenReturn(state);
    await tester.pumpWidget(
      themed(
        BlocProvider<SignInBloc>.value(value: bloc, child: const SignInView()),
      ),
    );
  }

  setUp(() => bloc = MockSignInBloc());

  testWidgets('the page reads the ways to sign in', (tester) async {
    final repository = MockSessionRepository();
    when(() => repository.providers).thenReturn(providers);

    await tester.pumpWidget(
      RepositoryProvider<SessionRepository>.value(
        value: repository,
        child: themed(const SignInPage()),
      ),
    );

    expect(find.text('Continuer avec Apple'), findsOneWidget);
    expect(find.text('Continuer avec Google'), findsOneWidget);
  });

  testWidgets('the consent comes before the first vote', (tester) async {
    await pumpView(tester, const SignInIdle(providers: providers));
    await tester.scrollUntilVisible(
      find.textContaining('opinions politiques'),
      200,
    );

    expect(find.textContaining('opinions politiques'), findsOneWidget);
    expect(find.textContaining('18 ans ou plus'), findsOneWidget);
    expect(find.textContaining('empreinte'), findsWidgets);
  });

  testWidgets('says why it asks for an account, and what it keeps', (
    tester,
  ) async {
    await pumpView(tester, const SignInIdle(providers: providers));

    expect(find.text('Identification'), findsOneWidget);
    expect(find.textContaining('le spam et les bots'), findsOneWidget);
    expect(find.textContaining('ni e-mail, ni nom, ni photo'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('ceo@ipapps.dev'), 200);
    expect(find.textContaining('ceo@ipapps.dev'), findsOneWidget);
  });

  testWidgets('never says anonymous', (tester) async {
    await pumpView(tester, const SignInIdle(providers: providers));

    expect(find.textContaining('anonym'), findsNothing);
  });

  testWidgets('a tap starts the sign-in', (tester) async {
    await pumpView(tester, const SignInIdle(providers: providers));

    await tester.tap(find.text('Continuer avec Google'));

    verify(
      () => bloc.add(const SignInRequested(SignInProvider.google)),
    ).called(1);
  });

  Finder buttonOf(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(BaroButton));
  final appleLogo = find.byWidgetPredicate(
    (widget) => widget is CustomPaint && widget.painter is AppleLogoPainter,
  );
  final googleLogo = find.byWidgetPredicate(
    (widget) =>
        widget is Image &&
        widget.image is AssetImage &&
        (widget.image as AssetImage).assetName == googleLogoAsset,
  );

  // Apple refuses a Sign in with Apple button in another color, or without
  // its logo.
  testWidgets('Apple gets a black button, with its logo', (tester) async {
    await pumpView(tester, const SignInIdle(providers: providers));

    final apple = buttonOf('Continuer avec Apple');
    expect(tester.widget<BaroButton>(apple).brand?.fill, Colors.black);
    expect(tester.widget<BaroButton>(apple).brand?.text, Colors.white);
    expect(find.descendant(of: apple, matching: appleLogo), findsOneWidget);
  });

  // The light theme of the branding guidelines of Google, with its own G.
  testWidgets('Google gets a white button with a grey line and its G', (
    tester,
  ) async {
    await pumpView(tester, const SignInIdle(providers: providers));

    final google = buttonOf('Continuer avec Google');
    final brand = tester.widget<BaroButton>(google).brand;
    expect(brand?.fill, Colors.white);
    expect(brand?.text, const Color(0xFF1F1F1F));
    expect(brand?.stroke, const Color(0xFF747775));
    expect(find.descendant(of: google, matching: googleLogo), findsOneWidget);
    expect(find.descendant(of: google, matching: appleLogo), findsNothing);
  });

  testWidgets('the G of Google is in the assets of the app', (tester) async {
    final logo = await rootBundle.load(googleLogoAsset);

    expect(logo.lengthInBytes, greaterThan(0));
  });

  testWidgets('a tap on Apple starts the Apple sign-in', (tester) async {
    await pumpView(tester, const SignInIdle(providers: providers));

    await tester.tap(find.text('Continuer avec Apple'));

    verify(
      () => bloc.add(const SignInRequested(SignInProvider.apple)),
    ).called(1);
  });

  testWidgets('without Apple, no Apple button', (tester) async {
    await pumpView(
      tester,
      const SignInIdle(providers: [SignInProvider.google]),
    );

    expect(find.text('Continuer avec Apple'), findsNothing);
    expect(appleLogo, findsNothing);
    expect(find.text('Continuer avec Google'), findsOneWidget);
  });

  testWidgets('a failure says so', (tester) async {
    await pumpView(
      tester,
      const SignInIdle(providers: providers, failed: true),
    );

    expect(find.text('La connexion a échoué. Réessayez.'), findsOneWidget);
  });

  testWidgets('the buttons keep clear of the bottom edge only', (
    tester,
  ) async {
    await pumpView(tester, const SignInIdle(providers: providers));

    final area = tester.widget<SafeArea>(
      find
          .ancestor(
            of: find.text('Continuer avec Apple'),
            matching: find.byType(SafeArea),
          )
          .first,
    );
    expect(area.top, isFalse);
    expect(area.bottom, isTrue);
  });

  testWidgets('shows a progress indicator while working', (tester) async {
    await pumpView(tester, const SignInWorking());

    expect(find.byType(LoadingView), findsOneWidget);
  });

  testWidgets('a success closes the screen with a yes', (tester) async {
    whenListen(
      bloc,
      Stream<SignInState>.value(const SignInDone()),
      initialState: const SignInWorking(),
    );
    Object? answer;
    await tester.pumpWidget(
      routed(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              answer = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (context) => BlocProvider<SignInBloc>.value(
                    value: bloc,
                    child: const SignInView(),
                  ),
                ),
              );
            },
            child: const Text('Ouvrir'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();

    expect(answer, isTrue);
  });
}
