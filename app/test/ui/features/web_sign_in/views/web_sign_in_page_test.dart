import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:votidien/data/repositories/web_session_repository.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:votidien/domain/models/web_sign_in.dart';
import 'package:votidien/ui/core/provider_button.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/web_closed_view.dart';
import 'package:votidien/ui/features/web_sign_in/bloc/web_sign_in_bloc.dart';
import 'package:votidien/ui/features/web_sign_in/views/web_sign_in_page.dart';
import 'package:web_sign_in/zones.dart';

import '../../../../helpers/fake_link_launcher.dart';
import '../../../../helpers/fixtures.dart';
import '../../../../helpers/routed.dart';

class MockWebSignInBloc extends MockBloc<WebSignInEvent, WebSignInState>
    implements WebSignInBloc {}

void main() {
  late MockWebSignInBloc bloc;

  const offer = WebSignInOffer(
    challenge: 'abc',
    googleClientId: 'google-client',
    providers: [SignInProvider.apple, SignInProvider.google],
  );
  const check = WebCheck(siteKey: 'site-key', proof: 'proof');

  final erasurePage = Uri.parse('http://localhost:3000/suppression');

  Widget view() => BlocProvider<WebSignInBloc>.value(
    value: bloc,
    child: WebSignInView(erasurePage: erasurePage),
  );

  Future<void> pumpView(WidgetTester tester, WebSignInState state) async {
    when(() => bloc.state).thenReturn(state);
    await tester.pumpWidget(themed(view()));
  }

  setUp(() => bloc = MockWebSignInBloc());

  testWidgets('the page prepares the sign-in on its own', (tester) async {
    final repository = MockWebSessionRepository();
    when(repository.prepare).thenAnswer((_) async => offer);
    when(() => repository.erasurePage).thenReturn(erasurePage);

    await tester.pumpWidget(
      RepositoryProvider<WebSessionRepository>.value(
        value: repository,
        child: themed(const WebSignInPage()),
      ),
    );
    expect(find.byType(LoadingView), findsOneWidget);
    expect(find.text('Identification'), findsOneWidget);
    await tester.pump();

    expect(find.text('Continuer avec Apple'), findsOneWidget);
    expect(
      tester.widget<WebSignInView>(find.byType(WebSignInView)).erasurePage,
      erasurePage,
    );
  });

  testWidgets('the consent names Cloudflare and the erasure', (tester) async {
    final launcher = FakeLinkLauncher();
    UrlLauncherPlatform.instance = launcher;
    await pumpView(tester, const WebSignInReady(offer));

    expect(find.textContaining('Cloudflare'), findsOneWidget);
    expect(find.textContaining('À propos'), findsNothing);
    await tester.ensureVisible(find.text('Effacer mes votes'));
    await tester.pump();
    expect(find.textContaining('opinions politiques'), findsOneWidget);
    expect(find.textContaining('18 ans ou plus'), findsOneWidget);
    await tester.tap(find.text('Effacer mes votes'));

    expect(launcher.opened, 'http://localhost:3000/suppression');
  });

  testWidgets('the button of Apple opens its window', (tester) async {
    await pumpView(tester, const WebSignInReady(offer));

    await tester.tap(find.text('Continuer avec Apple'));

    verify(() => bloc.add(const WebSignInAppleRequested())).called(1);
  });

  testWidgets('the button of Google is its own, tied to the challenge', (
    tester,
  ) async {
    await pumpView(tester, const WebSignInReady(offer));

    expect(find.text('Continuer avec Google'), findsNothing);
    final zone = tester.widget<GoogleZone>(find.byType(GoogleZone));
    expect(zone.clientId, 'google-client');
    expect(zone.nonce, 'abc');
    zone.onToken('id');

    verify(() => bloc.add(const WebSignInGoogleAnswered('id'))).called(1);
  });

  testWidgets('the buttons keep clear of the bottom edge only', (
    tester,
  ) async {
    await pumpView(tester, const WebSignInReady(offer));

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

  testWidgets('both buttons have the same size', (tester) async {
    await pumpView(tester, const WebSignInReady(offer));

    expect(
      tester.getSize(find.byType(GoogleZone)),
      tester.getSize(find.byType(ProviderButton)),
    );
  });

  testWidgets('a blocked account is not offered', (tester) async {
    await pumpView(
      tester,
      const WebSignInReady(
        WebSignInOffer(
          challenge: 'abc',
          googleClientId: 'google-client',
          providers: [SignInProvider.google],
        ),
      ),
    );

    expect(find.text('Continuer avec Apple'), findsNothing);
    expect(find.byType(GoogleZone), findsOneWidget);
  });

  testWidgets('the check carries the proof, and answers once done', (
    tester,
  ) async {
    await pumpView(tester, const WebSignInChecking(check));

    expect(find.textContaining('contre les robots'), findsOneWidget);
    final zone = tester.widget<TurnstileZone>(find.byType(TurnstileZone));
    expect(zone.siteKey, 'site-key');
    expect(zone.action, 'connexion');
    expect(zone.data, 'proof');
    zone
      ..onTicket('ticket')
      ..onFailure();

    verify(() => bloc.add(const WebSignInChecked('ticket'))).called(1);
    verify(() => bloc.add(const WebSignInCheckFailed())).called(1);
  });

  testWidgets('a failure can start again', (tester) async {
    await pumpView(tester, const WebSignInFailure());

    expect(find.text('La connexion a échoué. Réessayez.'), findsOneWidget);
    await tester.tap(find.text('Réessayer'));

    verify(() => bloc.add(const WebSignInStarted())).called(1);
  });

  testWidgets('shows a progress indicator while signing in', (tester) async {
    await pumpView(tester, const WebSignInSending());

    expect(find.byType(LoadingView), findsOneWidget);
  });

  testWidgets('a closed website sends to the app', (tester) async {
    final launcher = FakeLinkLauncher();
    UrlLauncherPlatform.instance = launcher;
    await pumpView(tester, const WebSignInClosed());

    expect(find.byType(WebClosedView), findsOneWidget);
    expect(find.textContaining(webClosedText), findsOneWidget);
    await tester.tap(find.text("Voter dans l'application"));

    expect(launcher.opened, endsWith('/app'));
  });

  testWidgets('a success closes the screen with a yes', (tester) async {
    whenListen(
      bloc,
      Stream<WebSignInState>.value(const WebSignInDone()),
      initialState: const WebSignInSending(),
    );
    Object? answer;
    await tester.pumpWidget(
      routed(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              answer = await Navigator.of(context).push<bool>(
                MaterialPageRoute(builder: (context) => view()),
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

  testWidgets('the check fits in a very narrow window', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpView(tester, const WebSignInChecking(check));

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(TurnstileZone)).height, 140);
  });
}
