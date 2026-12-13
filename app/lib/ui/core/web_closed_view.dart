import 'dart:async';

import 'package:flutter/material.dart';
import 'package:votidien/ui/core/open_link.dart';
import 'package:votidien/ui/core/states.dart';

const webClosedText = 'Le vote sur le web est fermé pour le moment.';

/// A phone goes to its store, a computer to the page with both of them.
void openStores() => unawaited(openLink(Uri.base.resolve('/app')));

/// The website does not vote for now, but the app does.
class WebClosedView extends StatelessWidget {
  const WebClosedView({super.key});

  @override
  Widget build(BuildContext context) {
    return const MessageView(
      title: 'Vote fermé',
      message: "$webClosedText L'application, elle, reste ouverte.",
      actionLabel: "Voter dans l'application",
      onAction: openStores,
    );
  }
}
