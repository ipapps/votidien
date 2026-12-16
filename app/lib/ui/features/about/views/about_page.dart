import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:votidien/data/repositories/reminder_repository.dart';
import 'package:votidien/data/repositories/session_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/vote_repository.dart';
import 'package:votidien/ui/core/blue_panel.dart';
import 'package:votidien/ui/core/french_format.dart';
import 'package:votidien/ui/core/open_link.dart';
import 'package:votidien/ui/core/resume_listener.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/core/theme.dart';
import 'package:votidien/ui/features/about/bloc/about_bloc.dart';
import 'package:votidien/ui/features/about/views/settings_rows.dart';

/// The page that Google Play and the App Store ask for. It also holds what
/// this screen no longer says: the legal notices, what is kept, and that
/// Votidien is no poll.
final Uri privacyPolicyUrl = Uri.parse(
  'https://votidien.ipapps.dev/confidentialite',
);

/// The name of the version, as `pubspec.yaml` gives it. A test keeps the two
/// equal, so a version bumped in one place alone stops the check.
const appVersion = '0.4.0';

/// The settings of the voter, then the link to the privacy policy.
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => AboutBloc(
        sessionRepository: context.read<SessionRepository>(),
        voteRepository: context.read<VoteRepository>(),
        reminderRepository: context.read<ReminderRepository>(),
        todayRepository: context.read<TodayRepository>(),
      )..add(const AboutStarted()),
      child: const AboutView(),
    );
  }
}

class AboutView extends StatelessWidget {
  const AboutView({super.key});

  @override
  Widget build(BuildContext context) {
    return ResumeListener(
      onResume: () => context.read<AboutBloc>().add(const AboutStarted()),
      child: Scaffold(
        body: Column(
          children: [
            const TitlePanel(title: 'À propos', canGoBack: false),
            Expanded(
              child: PageColumn(
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Text(
                      'Votidien est un projet non commercial : un baromètre '
                      'quotidien de la présidentielle. Nous ne récoltons que '
                      'vos votes, et nous ne vendons rien.',
                      style: bodyStyle(17, color: baroBlue),
                    ),
                    const SizedBox(height: 24),
                    BlocBuilder<AboutBloc, AboutState>(
                      builder: (context, state) => switch (state) {
                        AboutLoading() => const LoadingView(),
                        AboutLoaded() => _MyData(state: state),
                      },
                    ),
                    const SizedBox(height: 24),
                    SettingsGroup(
                      rows: [
                        SettingsRow(
                          title: 'Confidentialité et mentions légales',
                          icon: Icons.open_in_new,
                          onTap: () => openLink(privacyPolicyUrl),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Version $appVersion',
                      textAlign: TextAlign.center,
                      style: bodyStyle(13, color: baroMuted),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MyData extends StatelessWidget {
  const _MyData({required this.state});

  final AboutLoaded state;

  String? get _notice {
    return switch (state.notice) {
      AboutNotice.renewalStopped => 'La reconduction est arrêtée.',
      AboutNotice.erased => 'Vos votes et votre empreinte sont effacés.',
      AboutNotice.failed => "L'opération a échoué. Réessayez.",
      AboutNotice.remindersRefused =>
        'Autorisez les notifications dans les réglages du téléphone.',
      null => null,
    };
  }

  Future<void> _confirmErasure(BuildContext context) async {
    final bloc = context.read<AboutBloc>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tout effacer ?'),
        content: const Text(
          'Vos votes et votre empreinte seront supprimés. '
          'Cette opération est définitive.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Effacer'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) bloc.add(const AboutErasureConfirmed());
  }

  /// Back from the sign-in, the screen shows again and its ResumeListener
  /// reads the account again.
  void _signIn(BuildContext context) {
    unawaited(context.push<bool>('/connexion'));
  }

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<AboutBloc>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 24,
      children: [
        if (_notice case final notice?)
          Text(
            notice,
            style: bodyStyle(15, weight: FontWeight.w600, color: baroBlue),
          ),
        SettingsGroup(
          rows: [
            SettingsSwitchRow(
              title: 'Rappels quotidiens',
              subtitle: switch (state.hours) {
                final hours? => votingHoursText(
                  hours.opens,
                  hours.firstCloses,
                  hours.secondCloses,
                ),
                null => null,
              },
              value: state.reminders,
              onChanged: (on) => bloc.add(AboutRemindersChanged(on: on)),
            ),
          ],
        ),
        SettingsGroup(
          rows: [
            if (state.renewing)
              SettingsRow(
                title: 'Arrêter la reconduction',
                onTap: () => bloc.add(const AboutRenewalStopped()),
              ),
            if (state.signedIn)
              SettingsRow(
                title: 'Effacer mes votes',
                subtitle: 'Suppression définitive',
                onTap: () => _confirmErasure(context),
              )
            else
              SettingsRow(
                title: 'Se connecter',
                subtitle: 'Pour vous permettre de voter.',
                onTap: () => _signIn(context),
              ),
          ],
        ),
      ],
    );
  }
}
