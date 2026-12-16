import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:votidien/data/repositories/reminder_repository.dart';
import 'package:votidien/data/repositories/session_repository.dart';
import 'package:votidien/data/repositories/today_repository.dart';
import 'package:votidien/data/repositories/vote_repository.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/core/states.dart';
import 'package:votidien/ui/features/about/bloc/about_bloc.dart';
import 'package:votidien/ui/features/about/views/about_page.dart';

import '../../../../helpers/fake_link_launcher.dart';
import '../../../../helpers/fixtures.dart';
import '../../../../helpers/routed.dart';

class MockAboutBloc extends MockBloc<AboutEvent, AboutState>
    implements AboutBloc {}

void main() {
  late MockAboutBloc bloc;

  Future<void> pumpView(WidgetTester tester, AboutState state) async {
    when(() => bloc.state).thenReturn(state);
    tester.view.physicalSize = const Size(1170, 6000);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      routed(
        BlocProvider<AboutBloc>.value(value: bloc, child: const AboutView()),
      ),
    );
  }

  setUp(() => bloc = MockAboutBloc());

  testWidgets('the page reads who is signed in', (tester) async {
    final voteRepository = MockVoteRepository();
    when(voteRepository.getMyDay).thenAnswer((_) async => null);
    final reminderRepository = MockReminderRepository();
    when(reminderRepository.isEnabled).thenAnswer((_) async => false);
    final todayRepository = MockTodayRepository();
    when(todayRepository.getToday).thenAnswer((_) async => today());
    tester.view.physicalSize = const Size(1170, 6000);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<SessionRepository>.value(
            value: MockSessionRepository(),
          ),
          RepositoryProvider<VoteRepository>.value(value: voteRepository),
          RepositoryProvider<ReminderRepository>.value(
            value: reminderRepository,
          ),
          RepositoryProvider<TodayRepository>.value(value: todayRepository),
        ],
        child: routed(const AboutPage()),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Se connecter'), findsOneWidget);
    expect(find.text('Pour vous permettre de voter.'), findsOneWidget);
    expect(find.text('8h / 18h / 20h'), findsOneWidget);
  });

  testWidgets('a tab of its own has no back button', (tester) async {
    await pumpView(tester, const AboutLoading());

    expect(find.text('À propos'), findsOneWidget);
    expect(find.byTooltip('Retour'), findsNothing);
  });

  testWidgets('leaves the long texts to the privacy policy', (tester) async {
    await pumpView(tester, const AboutLoading());

    expect(find.byType(LoadingView), findsOneWidget);
    expect(find.text('Confidentialité et mentions légales'), findsOneWidget);
    expect(find.text("Ceci n'est pas un sondage"), findsNothing);
    expect(find.textContaining('I.P.APPS'), findsNothing);
    expect(find.textContaining('anonym'), findsNothing);
  });

  testWidgets('opens on what Votidien is', (tester) async {
    await pumpView(tester, const AboutLoaded(signedIn: true));

    final intro = find.textContaining('projet non commercial');
    expect(intro, findsOneWidget);
    expect(find.textContaining('nous ne vendons rien'), findsOneWidget);
    expect(
      tester.getTopLeft(intro).dy,
      lessThan(tester.getTopLeft(find.text('Rappels quotidiens')).dy),
    );
  });

  testWidgets('the settings come first, then the policy', (tester) async {
    await pumpView(tester, const AboutLoaded(signedIn: true));

    final reminders = tester.getTopLeft(find.text('Rappels quotidiens')).dy;
    final votes = tester.getTopLeft(find.text('Effacer mes votes')).dy;
    final policy = tester
        .getTopLeft(find.text('Confidentialité et mentions légales'))
        .dy;
    expect(reminders, lessThan(votes));
    expect(votes, lessThan(policy));
  });

  test('the version is the name of the version in pubspec.yaml', () {
    final line = File(
      'pubspec.yaml',
    ).readAsLinesSync().firstWhere((line) => line.startsWith('version:'));
    final name = line.substring('version:'.length).trim().split('+').first;

    expect(appVersion, name);
  });

  testWidgets('the version of the app closes the page', (tester) async {
    await pumpView(tester, const AboutLoaded(signedIn: true));

    final version = find.text('Version $appVersion');
    await tester.scrollUntilVisible(version, 100);
    expect(version, findsOneWidget);
    expect(
      tester.getTopLeft(version).dy,
      greaterThan(
        tester.getTopLeft(find.text('Confidentialité et mentions légales')).dy,
      ),
    );
  });

  testWidgets('the privacy policy opens in the browser of the phone', (
    tester,
  ) async {
    final launcher = FakeLinkLauncher();
    UrlLauncherPlatform.instance = launcher;
    await pumpView(tester, const AboutLoading());

    await tester.tap(find.text('Confidentialité et mentions légales'));
    await tester.pump();

    expect(launcher.opened, privacyPolicyUrl.toString());
    expect(launcher.opened, 'https://votidien.ipapps.dev/confidentialite');
    expect(launcher.mode, PreferredLaunchMode.externalApplication);
  });

  testWidgets('a signed-in voter can erase, after confirming', (tester) async {
    await pumpView(tester, const AboutLoaded(signedIn: true));

    await tester.tap(find.text('Effacer mes votes'));
    await tester.pumpAndSettle();
    expect(find.text('Tout effacer ?'), findsOneWidget);

    await tester.tap(find.text('Effacer'));
    await tester.pumpAndSettle();

    verify(() => bloc.add(const AboutErasureConfirmed())).called(1);
  });

  testWidgets('cancelling erases nothing', (tester) async {
    await pumpView(tester, const AboutLoaded(signedIn: true));

    await tester.tap(find.text('Effacer mes votes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();

    verifyNever(() => bloc.add(const AboutErasureConfirmed()));
  });

  testWidgets('closing the dialog erases nothing', (tester) async {
    await pumpView(tester, const AboutLoaded(signedIn: true));

    await tester.tap(find.text('Effacer mes votes'));
    await tester.pumpAndSettle();
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();

    verifyNever(() => bloc.add(const AboutErasureConfirmed()));
  });

  testWidgets('a renewal can be stopped', (tester) async {
    await pumpView(tester, const AboutLoaded(signedIn: true, renewing: true));

    await tester.tap(find.text('Arrêter la reconduction'));

    verify(() => bloc.add(const AboutRenewalStopped())).called(1);
  });

  testWidgets('the reminders can be turned on', (tester) async {
    await pumpView(tester, const AboutLoaded(signedIn: false));

    await tester.tap(find.byType(Switch));

    verify(() => bloc.add(const AboutRemindersChanged(on: true))).called(1);
  });

  testWidgets('the reminders can be turned off', (tester) async {
    await pumpView(
      tester,
      const AboutLoaded(signedIn: false, reminders: true),
    );

    await tester.tap(find.byType(Switch));

    verify(() => bloc.add(const AboutRemindersChanged(on: false))).called(1);
  });

  testWidgets('the daily reminders say their hours', (tester) async {
    await pumpView(
      tester,
      const AboutLoaded(
        signedIn: false,
        hours: VotingHours(
          opens: '08:00',
          firstCloses: '18:00',
          secondCloses: '20:00',
        ),
      ),
    );

    expect(find.text('Rappels quotidiens'), findsOneWidget);
    expect(find.text('8h / 18h / 20h'), findsOneWidget);
  });

  testWidgets('no section titles, and a final erasure', (tester) async {
    await pumpView(tester, const AboutLoaded(signedIn: true));

    expect(find.text('Rappels'), findsNothing);
    expect(find.text('Mes votes'), findsNothing);
    expect(find.text('Suppression définitive'), findsOneWidget);
  });

  testWidgets('no renewal, no link', (tester) async {
    await pumpView(tester, const AboutLoaded(signedIn: true));

    expect(find.text('Arrêter la reconduction'), findsNothing);
  });

  testWidgets('signing in leads to the connection, then reads again', (
    tester,
  ) async {
    await pumpView(tester, const AboutLoaded(signedIn: false));

    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();
    expect(find.text('page /connexion'), findsOneWidget);

    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();

    verify(() => bloc.add(const AboutStarted())).called(1);
  });

  testWidgets('each result of an action is told', (tester) async {
    const notices = {
      AboutNotice.renewalStopped: 'La reconduction est arrêtée.',
      AboutNotice.erased: 'Vos votes et votre empreinte sont effacés.',
      AboutNotice.failed: "L'opération a échoué. Réessayez.",
      AboutNotice.remindersRefused:
          'Autorisez les notifications dans les réglages du téléphone.',
    };
    for (final MapEntry(key: notice, value: text) in notices.entries) {
      await pumpView(tester, AboutLoaded(signedIn: true, notice: notice));
      await tester.pumpWidget(const SizedBox());
      await pumpView(tester, AboutLoaded(signedIn: true, notice: notice));

      expect(find.text(text), findsOneWidget);
    }
  });
}
