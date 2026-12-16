import 'package:go_router/go_router.dart';
import 'package:votidien/ui/features/site/views/voting_site_page.dart';
import 'package:votidien/ui/features/vote/views/web_vote_page.dart';
import 'package:votidien/ui/features/web_sign_in/views/web_sign_in_page.dart';

/// The screens of the voting page. They sit under the home screen, so that
/// somebody who opens one by its address still has a way back. An unknown
/// address leads to the day, rather than to an error page in English.
GoRouter buildWebRouter() {
  return GoRouter(
    onException: (context, state, router) => router.go('/'),
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const VotingSitePage(),
        routes: [
          GoRoute(
            path: 'vote',
            builder: (context, state) => const WebVotePage(),
          ),
          GoRoute(
            path: 'connexion',
            builder: (context, state) => const WebSignInPage(),
          ),
        ],
      ),
    ],
  );
}
