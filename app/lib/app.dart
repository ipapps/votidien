import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:votidien/data/repositories/candidate_repository.dart';
import 'package:votidien/data/repositories/reminder_repository.dart';
import 'package:votidien/data/repositories/results_repository.dart';
import 'package:votidien/data/repositories/session_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/vote_repository.dart';
import 'package:votidien/data/repositories/web_session_repository.dart';
import 'package:votidien/data/repositories/web_vote_repository.dart';
import 'package:votidien/data/services/device_proof_service.dart';
import 'package:votidien/data/services/identity_service.dart';
import 'package:votidien/data/services/public_files_client.dart';
import 'package:votidien/data/services/reminder_service.dart';
import 'package:votidien/data/services/secure_store.dart';
import 'package:votidien/data/services/vote_api_client.dart';
import 'package:votidien/data/services/web_sign_in_service.dart';
import 'package:votidien/ui/core/app_router.dart';
import 'package:votidien/ui/core/text_scaling.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/core/web_router.dart';
import 'package:votidien/ui/features/site/views/site_page.dart';
import 'package:web_sign_in/web_sign_in.dart' show cookieClient;

/// A build made without its addresses would read nothing and say nothing: it
/// stops at once instead.
Uri _given(Uri address, String name) {
  if (address.hasScheme && address.host.isNotEmpty) return address;
  throw ArgumentError.value(address, name, 'missing from the build');
}

/// Everything the screens read. Each entry point builds it once.
class Repositories {
  const Repositories({
    required this.candidates,
    required this.today,
    required this.results,
    required this.session,
    required this.votes,
    required this.reminders,
  });

  /// Lectures go to the CDN, the sign-in and the vote to the voting server.
  factory Repositories.connect({
    required Uri filesUrl,
    required Uri apiUrl,
    required List<IdentityService> identities,
    required DeviceProofService deviceProof,
  }) {
    final httpClient = http.Client();
    final filesClient = PublicFilesClient(
      baseUrl: _given(filesUrl, 'filesUrl'),
      httpClient: httpClient,
      now: DateTime.now,
    );
    final apiClient = VoteApiClient(
      baseUrl: _given(apiUrl, 'apiUrl'),
      httpClient: httpClient,
    );
    final store = SecureStore.ofThisPhone();
    final session = SessionRepository(
      identities: identities,
      deviceProof: deviceProof,
      apiClient: apiClient,
      store: store,
    );
    return Repositories(
      candidates: CandidateRepository(filesClient: filesClient),
      today: TodayRepository(filesClient: filesClient),
      results: ResultsRepository(filesClient: filesClient),
      session: session,
      votes: VoteRepository(
        session: session,
        apiClient: apiClient,
        store: store,
      ),
      reminders: ReminderRepository(
        service: ReminderService(plugin: FlutterLocalNotificationsPlugin()),
        store: store,
        now: DateTime.now,
        random: Random(),
      ),
    );
  }

  final CandidateRepository candidates;
  final TodayRepository today;
  final ResultsRepository results;
  final SessionRepository session;
  final VoteRepository votes;
  final ReminderRepository reminders;
}

class App extends StatelessWidget {
  const App({required this.repositories, super.key});

  final Repositories repositories;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: repositories.candidates),
        RepositoryProvider.value(value: repositories.today),
        RepositoryProvider.value(value: repositories.results),
        RepositoryProvider.value(value: repositories.session),
        RepositoryProvider.value(value: repositories.votes),
        RepositoryProvider.value(value: repositories.reminders),
      ],
      child: const _Screens(build: buildRouter),
    );
  }
}

/// The screens of the app, or those of the voting page.
class _Screens extends StatefulWidget {
  const _Screens({required this.build});

  final GoRouter Function() build;

  @override
  State<_Screens> createState() => _ScreensState();
}

class _ScreensState extends State<_Screens> {
  late final GoRouter _router = widget.build();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Votidien',
      // No debug ribbon: the store captures are taken from debug builds.
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: _router,
      // The blue panels turn the status bar white, only while they are
      // under it: everywhere else it stays dark on the white pages.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: LimitedTextScaling(child: child!),
      ),
    );
  }
}

/// What the website reads: the public files, and nothing that signs in, votes
/// or stays in the browser.
class SiteRepositories {
  const SiteRepositories({
    required this.candidates,
    required this.today,
    required this.results,
  });

  factory SiteRepositories.connect({required Uri filesUrl}) {
    final filesClient = PublicFilesClient(
      baseUrl: filesUrl,
      httpClient: http.Client(),
      now: DateTime.now,
    );
    return SiteRepositories(
      candidates: CandidateRepository(filesClient: filesClient),
      today: TodayRepository(filesClient: filesClient),
      results: ResultsRepository(filesClient: filesClient),
    );
  }

  final CandidateRepository candidates;
  final TodayRepository today;
  final ResultsRepository results;
}

/// The live view: the home screen of the app, read only, for computers.
class Site extends StatelessWidget {
  const Site({required this.repositories, super.key});

  final SiteRepositories repositories;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: repositories.candidates),
        RepositoryProvider.value(value: repositories.today),
        RepositoryProvider.value(value: repositories.results),
      ],
      child: MaterialApp(
        title: 'Votidien',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: const Locale('fr'),
        supportedLocales: const [Locale('fr')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => LimitedTextScaling(child: child!),
        home: const SitePage(),
      ),
    );
  }
}

/// What the voting page adds to the live view: a session and a vote.
class VotingSiteRepositories {
  const VotingSiteRepositories({
    required this.site,
    required this.session,
    required this.votes,
  });

  /// The files come from the website itself. The sign-in and the vote go
  /// straight to the voting server, with the cookie of the session.
  factory VotingSiteRepositories.connect({
    required Uri filesUrl,
    required Uri apiUrl,
    required WebSignInService signIn,
    required String googleClientId,
    required String turnstileSiteKey,
  }) {
    final apiClient = VoteApiClient(
      baseUrl: _given(apiUrl, 'apiUrl'),
      httpClient: cookieClient(),
    );
    final session = WebSessionRepository(
      service: signIn,
      apiClient: apiClient,
      googleClientId: googleClientId,
      turnstileSiteKey: turnstileSiteKey,
    );
    return VotingSiteRepositories(
      site: SiteRepositories.connect(filesUrl: filesUrl),
      session: session,
      votes: WebVoteRepository(session: session, apiClient: apiClient),
    );
  }

  final SiteRepositories site;
  final WebSessionRepository session;
  final WebVoteRepository votes;
}

/// The voting page: the live view, the ballot and the sign-in.
class VotingSite extends StatelessWidget {
  const VotingSite({required this.repositories, super.key});

  final VotingSiteRepositories repositories;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider.value(value: repositories.site.candidates),
        RepositoryProvider.value(value: repositories.site.today),
        RepositoryProvider.value(value: repositories.site.results),
        RepositoryProvider.value(value: repositories.session),
        RepositoryProvider.value(value: repositories.votes),
      ],
      child: const _Screens(build: buildWebRouter),
    );
  }
}
