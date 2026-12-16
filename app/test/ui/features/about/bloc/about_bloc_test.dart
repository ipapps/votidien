import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/features/about/bloc/about_bloc.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  late MockSessionRepository sessionRepository;
  late MockVoteRepository voteRepository;
  late MockReminderRepository reminderRepository;
  late MockTodayRepository todayRepository;

  const renewing = MyDay(
    votedRound1: false,
    votedRound2: false,
    renewing: true,
  );

  setUp(() {
    sessionRepository = MockSessionRepository();
    voteRepository = MockVoteRepository();
    reminderRepository = MockReminderRepository();
    todayRepository = MockTodayRepository();
    // Most tests leave the hours out; one gives them.
    when(todayRepository.getToday).thenThrow(const ContentUnavailable());
    when(
      () => reminderRepository.syncRenewal(any()),
    ).thenAnswer((_) async {});
    when(voteRepository.getMyDay).thenAnswer((_) async => renewing);
    when(reminderRepository.isEnabled).thenAnswer((_) async => false);
  });

  AboutBloc build() {
    return AboutBloc(
      sessionRepository: sessionRepository,
      voteRepository: voteRepository,
      reminderRepository: reminderRepository,
      todayRepository: todayRepository,
    );
  }

  blocTest<AboutBloc, AboutState>(
    'gives the hours of the reminders, as published',
    setUp: () =>
        when(todayRepository.getToday).thenAnswer((_) async => today()),
    build: build,
    act: (bloc) => bloc.add(const AboutStarted()),
    expect: () => [
      AboutLoaded(signedIn: true, renewing: true, hours: today().hours),
    ],
  );

  blocTest<AboutBloc, AboutState>(
    'knows a signed-in voter and their renewal',
    build: build,
    act: (bloc) => bloc.add(const AboutStarted()),
    expect: () => const [AboutLoaded(signedIn: true, renewing: true)],
  );

  blocTest<AboutBloc, AboutState>(
    'knows nobody without a session',
    setUp: () => when(voteRepository.getMyDay).thenAnswer((_) async => null),
    build: build,
    act: (bloc) => bloc.add(const AboutStarted()),
    expect: () => const [AboutLoaded(signedIn: false)],
  );

  blocTest<AboutBloc, AboutState>(
    'falls back on the session when the server cannot answer',
    setUp: () {
      when(voteRepository.getMyDay).thenThrow(const VoteUnavailable());
      when(sessionRepository.readToken).thenAnswer((_) async => 'session');
    },
    build: build,
    act: (bloc) => bloc.add(const AboutStarted()),
    expect: () => const [AboutLoaded(signedIn: true)],
  );

  blocTest<AboutBloc, AboutState>(
    'no session and no server means signed out',
    setUp: () {
      when(voteRepository.getMyDay).thenThrow(const VoteUnavailable());
      when(sessionRepository.readToken).thenAnswer((_) async => null);
    },
    build: build,
    act: (bloc) => bloc.add(const AboutStarted()),
    expect: () => const [AboutLoaded(signedIn: false)],
  );

  blocTest<AboutBloc, AboutState>(
    'a stopped renewal no longer rings',
    setUp: () {
      when(voteRepository.stopRenewal).thenAnswer((_) async {});
      when(voteRepository.getMyDay).thenAnswer((_) async => null);
    },
    build: build,
    act: (bloc) => bloc.add(const AboutRenewalStopped()),
    verify: (_) => verify(() => reminderRepository.syncRenewal(null)).called(1),
  );

  blocTest<AboutBloc, AboutState>(
    'an erased voter no longer rings',
    setUp: () {
      when(voteRepository.forgetMe).thenAnswer((_) async {});
      when(voteRepository.getMyDay).thenAnswer((_) async => null);
    },
    build: build,
    act: (bloc) => bloc.add(const AboutErasureConfirmed()),
    verify: (_) => verify(() => reminderRepository.syncRenewal(null)).called(1),
  );

  blocTest<AboutBloc, AboutState>(
    'stops the renewal',
    setUp: () => when(voteRepository.stopRenewal).thenAnswer((_) async {
      when(voteRepository.getMyDay).thenAnswer(
        (_) async => const MyDay(
          votedRound1: false,
          votedRound2: false,
          renewing: false,
        ),
      );
    }),
    build: build,
    act: (bloc) => bloc.add(const AboutRenewalStopped()),
    expect: () => const [
      AboutLoading(),
      AboutLoaded(signedIn: true, notice: AboutNotice.renewalStopped),
    ],
  );

  blocTest<AboutBloc, AboutState>(
    'erases everything',
    setUp: () => when(voteRepository.forgetMe).thenAnswer((_) async {
      when(voteRepository.getMyDay).thenAnswer((_) async => null);
    }),
    build: build,
    act: (bloc) => bloc.add(const AboutErasureConfirmed()),
    expect: () => const [
      AboutLoading(),
      AboutLoaded(signedIn: false, notice: AboutNotice.erased),
    ],
  );

  blocTest<AboutBloc, AboutState>(
    'an expired session shows the sign-in again',
    setUp: () {
      when(voteRepository.forgetMe).thenThrow(const SessionRequired());
      when(voteRepository.getMyDay).thenAnswer((_) async => null);
    },
    build: build,
    act: (bloc) => bloc.add(const AboutErasureConfirmed()),
    expect: () => const [AboutLoading(), AboutLoaded(signedIn: false)],
  );

  blocTest<AboutBloc, AboutState>(
    'a failure says so',
    setUp: () => when(
      voteRepository.stopRenewal,
    ).thenThrow(const VoteUnavailable()),
    build: build,
    act: (bloc) => bloc.add(const AboutRenewalStopped()),
    expect: () => const [
      AboutLoading(),
      AboutLoaded(
        signedIn: true,
        renewing: true,
        notice: AboutNotice.failed,
      ),
    ],
  );

  blocTest<AboutBloc, AboutState>(
    'knows whether the reminders are on',
    setUp: () => when(
      reminderRepository.isEnabled,
    ).thenAnswer((_) async => true),
    build: build,
    act: (bloc) => bloc.add(const AboutStarted()),
    expect: () => const [
      AboutLoaded(signedIn: true, renewing: true, reminders: true),
    ],
  );

  blocTest<AboutBloc, AboutState>(
    'keeps that knowledge when the server cannot answer',
    setUp: () {
      when(reminderRepository.isEnabled).thenAnswer((_) async => true);
      when(voteRepository.getMyDay).thenThrow(const VoteUnavailable());
      when(sessionRepository.readToken).thenAnswer((_) async => null);
    },
    build: build,
    act: (bloc) => bloc.add(const AboutStarted()),
    expect: () => const [AboutLoaded(signedIn: false, reminders: true)],
  );

  blocTest<AboutBloc, AboutState>(
    'turns the reminders on',
    setUp: () => when(reminderRepository.enable).thenAnswer((_) async {
      when(reminderRepository.isEnabled).thenAnswer((_) async => true);
      return true;
    }),
    build: build,
    act: (bloc) => bloc.add(const AboutRemindersChanged(on: true)),
    expect: () => const [
      AboutLoaded(signedIn: true, renewing: true, reminders: true),
    ],
  );

  blocTest<AboutBloc, AboutState>(
    'a refusal of the phone is explained',
    setUp: () => when(
      reminderRepository.enable,
    ).thenAnswer((_) async => false),
    build: build,
    act: (bloc) => bloc.add(const AboutRemindersChanged(on: true)),
    expect: () => const [
      AboutLoaded(
        signedIn: true,
        renewing: true,
        notice: AboutNotice.remindersRefused,
      ),
    ],
  );

  blocTest<AboutBloc, AboutState>(
    'turns the reminders off',
    setUp: () => when(reminderRepository.disable).thenAnswer((_) async {}),
    build: build,
    act: (bloc) => bloc.add(const AboutRemindersChanged(on: false)),
    expect: () => const [AboutLoaded(signedIn: true, renewing: true)],
    verify: (_) {
      verify(reminderRepository.disable).called(1);
      verifyNever(reminderRepository.enable);
    },
  );

  test('coming back during an erasure waits for it', () async {
    final erasing = Completer<void>();
    when(voteRepository.forgetMe).thenAnswer((_) => erasing.future);
    final bloc = build()
      ..add(const AboutErasureConfirmed())
      ..add(const AboutStarted());
    await pumpEventQueue();

    expect(bloc.state, const AboutLoading());
    verifyNever(voteRepository.getMyDay);

    when(voteRepository.getMyDay).thenAnswer((_) async => null);
    erasing.complete();
    await pumpEventQueue();
    expect(
      bloc.state,
      const AboutLoaded(signedIn: false),
    );
    await bloc.close();
  });

  test('a loaded page differs by each of its values', () {
    const page = AboutLoaded(signedIn: true);

    expect(page, const AboutLoaded(signedIn: true));
    expect(
      [
        const AboutLoaded(signedIn: false),
        const AboutLoaded(signedIn: true, renewing: true),
        const AboutLoaded(signedIn: true, reminders: true),
        const AboutLoaded(signedIn: true, hours: hours),
        const AboutLoaded(signedIn: true, notice: AboutNotice.erased),
      ],
      everyElement(isNot(page)),
    );
  });
}
