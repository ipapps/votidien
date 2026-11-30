import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/tab_shell.dart';
import 'package:votidien/ui/features/about/views/about_page.dart';
import 'package:votidien/ui/features/candidates/views/candidate_page.dart';
import 'package:votidien/ui/features/candidates/views/candidates_page.dart';
import 'package:votidien/ui/features/history/views/history_page.dart';
import 'package:votidien/ui/features/home/views/home_page.dart';
import 'package:votidien/ui/features/results/views/results_page.dart';
import 'package:votidien/ui/features/sign_in/views/sign_in_page.dart';
import 'package:votidien/ui/features/trends/views/trends_page.dart';
import 'package:votidien/ui/features/vote/views/vote_page.dart';

StatefulShellBranch _tab(String path, Widget page) {
  return StatefulShellBranch(
    routes: [
      GoRoute(
        path: path,
        pageBuilder: (context, state) => NoTransitionPage(child: page),
      ),
    ],
  );
}

/// Each tab keeps its screen while another one shows, so coming back to it
/// is instant. The screen then refreshes in the background (ResumeListener),
/// so it still shows fresh files. The branches follow the order of the tabs.
GoRouter buildRouter() {
  return GoRouter(
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => TabShell(shell: shell),
        branches: [
          _tab('/', const HomePage()),
          // A candidate's sheet opens inside the tab, under the tab bar.
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/candidats',
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: CandidatesPage()),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (context, state) =>
                        CandidatePage(id: state.pathParameters['id']!),
                  ),
                ],
              ),
            ],
          ),
          _tab('/tendance', const TrendsPage()),
          _tab('/a-propos', const AboutPage()),
          // Out of the tabs for now, still at its address.
          _tab('/historique', const HistoryPage()),
        ],
      ),
      GoRoute(path: '/vote', builder: (context, state) => const VotePage()),
      GoRoute(
        path: '/connexion',
        builder: (context, state) => const SignInPage(),
      ),
      GoRoute(
        path: '/resultats/:day',
        builder: (context, state) =>
            ResultsPage(day: state.pathParameters['day']!),
      ),
      GoRoute(
        path: '/mise-a-jour',
        builder: (context, state) => const Scaffold(
          body: MessageView(
            title: 'Mise à jour nécessaire',
            message:
                'Cette version de Votidien ne peut plus lire les résultats. '
                'Mettez-la à jour depuis votre boutique d’applications.',
          ),
        ),
      ),
    ],
  );
}
