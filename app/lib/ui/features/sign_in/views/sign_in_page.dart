import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/data/repositories/session_repository.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/provider_button.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/core/vote_consent.dart';
import 'package:votidien/ui/features/sign_in/bloc/sign_in_bloc.dart';

class SignInPage extends StatelessWidget {
  const SignInPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) =>
          SignInBloc(repository: context.read<SessionRepository>()),
      child: const SignInView(),
    );
  }
}

class SignInView extends StatelessWidget {
  const SignInView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BlocConsumer<SignInBloc, SignInState>(
        listener: (context, state) {
          if (state is SignInDone) context.pop(true);
        },
        builder: (context, state) => switch (state) {
          SignInWorking() || SignInDone() => const LoadingView(),
          SignInIdle() => _Consent(state: state),
        },
      ),
    );
  }
}

class _Consent extends StatelessWidget {
  const _Consent({required this.state});

  final SignInIdle state;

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
              children: const [VoteConsent()],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
              child: Column(
                children: [
                  if (state.failed)
                    Text(
                      'La connexion a échoué. Réessayez.',
                      style: bodyStyle(15, color: baroRed),
                    ),
                  for (final provider in state.providers)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: ProviderButton(
                        provider: provider,
                        onPressed: () => context.read<SignInBloc>().add(
                          SignInRequested(provider),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
