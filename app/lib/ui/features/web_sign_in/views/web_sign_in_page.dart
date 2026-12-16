import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/data/repositories/web_session_repository.dart';
import 'package:votidien/domain/models/sign_in_provider.dart';
import 'package:votidien/domain/models/web_sign_in.dart';
import 'package:votidien/ui/core/baro_button.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/provider_button.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/core/vote_consent.dart';
import 'package:votidien/ui/core/web_closed_view.dart';
import 'package:votidien/ui/features/web_sign_in/bloc/web_sign_in_bloc.dart';
import 'package:web_sign_in/zones.dart';

/// What the server expects the check to be named.
const _checkAction = 'connexion';

class WebSignInPage extends StatelessWidget {
  const WebSignInPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) =>
          WebSignInBloc(repository: context.read<WebSessionRepository>())
            ..add(const WebSignInStarted()),
      child: WebSignInView(
        erasurePage: context.read<WebSessionRepository>().erasurePage,
      ),
    );
  }
}

class WebSignInView extends StatelessWidget {
  const WebSignInView({required this.erasurePage, super.key});

  /// Where the votes are erased, on the server of this build.
  final Uri erasurePage;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BlocConsumer<WebSignInBloc, WebSignInState>(
        listener: (context, state) {
          if (state is WebSignInDone) context.pop(true);
        },
        builder: (context, state) => switch (state) {
          WebSignInSending() || WebSignInDone() => const LoadingView(),
          WebSignInClosed() => const WebClosedView(),
          WebSignInPreparing() => _Consent(erasurePage, step: const _Waiting()),
          WebSignInReady(:final offer) => _Consent(
            erasurePage,
            step: _Accounts(offer),
          ),
          WebSignInChecking(:final check) => _Consent(
            erasurePage,
            step: _Check(check),
          ),
          WebSignInFailure() => _Consent(erasurePage, step: const _Retry()),
        },
      ),
    );
  }
}

/// The consent stays on screen while the steps follow each other under it.
class _Consent extends StatelessWidget {
  const _Consent(this.erasurePage, {required this.step});

  final Uri erasurePage;
  final Widget step;

  @override
  Widget build(BuildContext context) {
    return PageColumn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TitlePanel(title: 'Identification'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [VoteConsent(erasurePage: erasurePage)],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
              child: step,
            ),
          ),
        ],
      ),
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(height: BaroButton.height, child: LoadingView());
  }
}

class _Accounts extends StatelessWidget {
  const _Accounts(this.offer);

  final WebSignInOffer offer;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<WebSignInBloc>();
    return Column(
      spacing: 12,
      children: [
        for (final provider in offer.providers)
          switch (provider) {
            SignInProvider.apple => ProviderButton(
              provider: provider,
              onPressed: () => bloc.add(const WebSignInAppleRequested()),
            ),
            SignInProvider.google => GoogleZone(
              clientId: offer.googleClientId,
              nonce: offer.challenge,
              height: BaroButton.height,
              onToken: (token) => bloc.add(WebSignInGoogleAnswered(token)),
            ),
          },
      ],
    );
  }
}

class _Check extends StatelessWidget {
  const _Check(this.check);

  final WebCheck check;

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<WebSignInBloc>();
    return Column(
      spacing: 12,
      children: [
        Text(
          'Dernière étape : une vérification contre les robots.',
          textAlign: TextAlign.center,
          style: bodyStyle(15, color: baroBlue),
        ),
        TurnstileZone(
          siteKey: check.siteKey,
          action: _checkAction,
          data: check.proof,
          onTicket: (ticket) => bloc.add(WebSignInChecked(ticket)),
          onFailure: () => bloc.add(const WebSignInCheckFailed()),
        ),
      ],
    );
  }
}

class _Retry extends StatelessWidget {
  const _Retry();

  @override
  Widget build(BuildContext context) {
    return Column(
      spacing: 12,
      children: [
        Text(
          'La connexion a échoué. Réessayez.',
          style: bodyStyle(15, color: baroRed),
        ),
        BaroButton(
          label: 'Réessayer',
          onPressed: () =>
              context.read<WebSignInBloc>().add(const WebSignInStarted()),
        ),
      ],
    );
  }
}
