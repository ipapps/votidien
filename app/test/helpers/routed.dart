import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/ui/core/text_scaling.dart';
import 'package:votidien/ui/core/theme.dart';

import 'still_animations.dart';

/// Puts a screen at `/`, and a stand-in on every other address, so that a test
/// can see where a button leads and come back with [popResult]. A screen given
/// as [extra] answers at `/vote`, for what must be left by going back.
Widget routed(Widget child, {Object? popResult, Widget? extra}) {
  Widget standIn(BuildContext context, GoRouterState state) {
    return Scaffold(
      body: Column(
        children: [
          Text('page ${state.uri.path}'),
          TextButton(
            onPressed: () => context.pop(popResult),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  return MaterialApp.router(
    theme: buildTheme(),
    // As in the app: the text grows no more than the screens allow.
    builder: (context, child) =>
        stillAnimations(context, LimitedTextScaling(child: child!)),
    routerConfig: GoRouter(
      routes: [
        GoRoute(path: '/', builder: (context, state) => child),
        if (extra != null)
          GoRoute(path: '/vote', builder: (context, state) => extra),
        GoRoute(path: '/:first', builder: standIn),
        GoRoute(path: '/:first/:second', builder: standIn),
      ],
    ),
  );
}
