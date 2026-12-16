import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/app.dart';
import 'package:votidien/data/services/device_proof_service.dart';
import 'package:votidien/data/services/web_sign_in_service.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/ballot_choice.dart';
import 'package:votidien/ui/features/home/views/home_page.dart';
import 'package:votidien/ui/features/site/views/site_page.dart';
import 'package:votidien/ui/features/site/views/voting_site_page.dart';

import 'helpers/fixtures.dart';

void main() {
  Repositories mocked() {
    final todayRepository = MockTodayRepository();
    final candidates = MockCandidateRepository();
    final votes = MockVoteRepository();
    when(todayRepository.getToday).thenAnswer((_) async => today());
    when(
      candidates.getCandidatesById,
    ).thenAnswer((_) async => candidatesById);
    when(votes.getMyDay).thenAnswer((_) async => null);
    final reminders = MockReminderRepository();
    when(() => reminders.sync(any())).thenAnswer((_) async {});
    when(() => reminders.syncRenewal(any())).thenAnswer((_) async {});
    return Repositories(
      candidates: candidates,
      today: todayRepository,
      results: MockResultsRepository(),
      session: MockSessionRepository(),
      votes: votes,
      reminders: reminders,
    );
  }

  testWidgets('opens on the day, in French', (tester) async {
    await tester.pumpWidget(App(repositories: mocked()));
    await tester.pumpAndSettle();

    expect(find.byType(HomePage), findsOneWidget);
    final context = tester.element(find.byType(HomePage));
    expect(Localizations.localeOf(context), const Locale('fr'));
  });

  testWidgets('keeps a dark status bar on the white pages', (tester) async {
    await tester.pumpWidget(App(repositories: mocked()));
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is AnnotatedRegion<SystemUiOverlayStyle> &&
            widget.value == SystemUiOverlayStyle.dark,
      ),
      findsOneWidget,
    );
  });

  testWidgets('shows no debug ribbon, for the store captures', (tester) async {
    await tester.pumpWidget(App(repositories: mocked()));
    await tester.pumpAndSettle();

    expect(find.byType(CheckedModeBanner), findsNothing);
  });

  testWidgets('closing the app lets its router go', (tester) async {
    await tester.pumpWidget(App(repositories: mocked()));
    await tester.pumpAndSettle();
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    final router = app.routerConfig! as GoRouter;
    expect(
      ChangeNotifier.debugAssertNotDisposed(router.routerDelegate),
      isTrue,
    );

    await tester.pumpWidget(const SizedBox());

    expect(
      () => ChangeNotifier.debugAssertNotDisposed(router.routerDelegate),
      throwsFlutterError,
    );
  });

  test('connects every repository', () {
    final repositories = Repositories.connect(
      filesUrl: Uri.parse('https://cdn.test'),
      apiUrl: Uri.parse('https://api.test'),
      identities: const [],
      deviceProof: AppleDeviceProof(),
    );

    expect(repositories.session.providers, isEmpty);
  });
  test('the session stays in the keychain of this phone', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    final options = <Object?>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(channel, (call) async {
            options.add((call.arguments as Map<Object?, Object?>)['options']);
            return call.method == 'readAll' ? <String, String>{} : null;
          });
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
    });
    final repositories = Repositories.connect(
      filesUrl: Uri.parse('https://cdn.test'),
      apiUrl: Uri.parse('https://api.test'),
      identities: const [],
      deviceProof: AppleDeviceProof(),
    );

    expect(await repositories.session.readToken(), isNull);

    expect(options, isNotEmpty);
    for (final option in options) {
      expect(
        (option! as Map<Object?, Object?>)['accessibility'],
        'first_unlock_this_device',
      );
    }
  });

  testWidgets('the website opens on the day, in French', (tester) async {
    final todayRepository = MockTodayRepository();
    final candidates = MockCandidateRepository();
    when(todayRepository.getToday).thenAnswer((_) async => today());
    when(
      candidates.getCandidatesById,
    ).thenAnswer((_) async => candidatesById);

    await tester.pumpWidget(
      Site(
        repositories: SiteRepositories(
          candidates: candidates,
          today: todayRepository,
          results: MockResultsRepository(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(SitePage), findsOneWidget);
    final context = tester.element(find.byType(SitePage));
    expect(Localizations.localeOf(context), const Locale('fr'));
    expect(find.text('Vote fermé'), findsOneWidget);
    expect(find.byType(CheckedModeBanner), findsNothing);
  });

  testWidgets('the voting page opens on the day, in French', (tester) async {
    final todayRepository = MockTodayRepository();
    final candidates = MockCandidateRepository();
    when(todayRepository.getToday).thenAnswer((_) async => today());
    when(
      candidates.getCandidatesById,
    ).thenAnswer((_) async => candidatesById);

    await tester.pumpWidget(
      VotingSite(
        repositories: VotingSiteRepositories(
          site: SiteRepositories(
            candidates: candidates,
            today: todayRepository,
            results: MockResultsRepository(),
          ),
          session: MockWebSessionRepository(),
          votes: MockWebVoteRepository(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(VotingSitePage), findsOneWidget);
    final context = tester.element(find.byType(VotingSitePage));
    expect(Localizations.localeOf(context), const Locale('fr'));
  });

  test('the voting page connects its session to its votes', () async {
    final repositories = VotingSiteRepositories.connect(
      filesUrl: Uri.parse('https://votidien.test/'),
      apiUrl: Uri.parse('https://api.test/'),
      signIn: WebSignInService(
        appleClientId: 'dev.test.web',
        appleReturnUrl: Uri.parse('https://votidien.test/voter/'),
      ),
      googleClientId: 'google-client',
      turnstileSiteKey: 'site-key',
    );
    repositories.session.mayBeOpen = false;

    expect(repositories.site.today, isNotNull);
    await expectLater(
      repositories.votes.vote(
        day: '2027-01-12',
        round: 1,
        choice: const BlankChoice(),
        renew: false,
      ),
      throwsA(isA<SessionRequired>()),
    );
  });

  test('the website reads the public files of its own origin', () {
    final repositories = SiteRepositories.connect(
      filesUrl: Uri.parse('https://votidien.test/'),
    );

    expect(repositories.candidates, isNotNull);
    expect(repositories.today, isNotNull);
    expect(repositories.results, isNotNull);
  });
}
