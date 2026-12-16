import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/ballot_choice.dart';
import 'package:votidien/domain/models/candidate.dart';
import 'package:votidien/domain/models/today.dart';
import 'package:votidien/ui/features/vote/bloc/vote_bloc.dart';

import '../../../../helpers/fixtures.dart';

void main() {
  late MockTodayRepository todayRepository;
  late MockCandidateRepository candidateRepository;
  late MockVoteRepository voteRepository;
  late MockReminderRepository reminderRepository;

  final withdrawn = candidate('zoe', active: false);
  final deadline = DateTime.utc(2027, 1, 12, 17);

  const duel = Duel(first: 'alix', second: 'zoe');

  VoteBloc build() {
    return VoteBloc(
      todayRepository: todayRepository,
      candidateRepository: candidateRepository,
      voteRepository: voteRepository,
      reminderRepository: reminderRepository,
      now: () => serverNow,
      random: ZeroRandom(),
    );
  }

  VoteBallot ballot({
    BallotChoice? lastChoice,
    String? pickedId,
    bool blankPicked = false,
    bool renew = false,
    bool submitting = false,
    bool signInNeeded = false,
    bool problem = false,
  }) {
    return VoteBallot(
      day: '2027-01-12',
      round: 1,
      closesAt: '18:00',
      deadline: deadline,
      candidates: [alix],
      lastChoice: lastChoice,
      pickedId: pickedId,
      blankPicked: blankPicked,
      renew: renew,
      submitting: submitting,
      signInNeeded: signInNeeded,
      problem: problem,
    );
  }

  void voteAnswers(Object error) {
    when(
      () => voteRepository.vote(
        day: '2027-01-12',
        round: 1,
        choice: const CandidateChoice('alix'),
        renew: false,
      ),
    ).thenThrow(error);
  }

  setUpAll(() => registerFallbackValue(const BlankChoice()));

  setUp(() {
    todayRepository = MockTodayRepository();
    candidateRepository = MockCandidateRepository();
    voteRepository = MockVoteRepository();
    reminderRepository = MockReminderRepository();
    when(reminderRepository.isEnabled).thenAnswer((_) async => false);
    when(reminderRepository.enable).thenAnswer((_) async => true);
    when(reminderRepository.askForRenewalEnd).thenAnswer((_) async {});
    when(
      () => reminderRepository.syncRenewal(any()),
    ).thenAnswer((_) async {});
    when(
      todayRepository.getToday,
    ).thenAnswer((_) async => today(open: openRound()));
    when(
      candidateRepository.getCandidates,
    ).thenAnswer((_) async => [alix, withdrawn]);
    when(voteRepository.getMyDay).thenAnswer((_) async => null);
    when(voteRepository.wantsRenewal).thenAnswer((_) async => true);
    when(
      () => voteRepository.getLastChoice(round: 1),
    ).thenAnswer((_) async => null);
  });

  group('opening', () {
    blocTest<VoteBloc, VoteState>(
      'lists the active candidates',
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      expect: () => [const VoteLoading(), ballot(renew: true)],
    );

    blocTest<VoteBloc, VoteState>(
      'draws a random order',
      setUp: () => when(
        candidateRepository.getCandidates,
      ).thenAnswer((_) async => [alix, basile, camille]),
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      verify: (bloc) {
        // With a generator that always draws zero, the list rotates.
        final ids = (bloc.state as VoteBallot).candidates.map((c) => c.id);
        expect(ids, ['basile', 'camille', 'alix']);
      },
    );

    blocTest<VoteBloc, VoteState>(
      'the second round only offers the duel, even a withdrawn finalist',
      setUp: () {
        when(todayRepository.getToday).thenAnswer(
          (_) async => today(open: openRound(round: 2), duel: duel),
        );
        when(
          candidateRepository.getCandidates,
        ).thenAnswer((_) async => [alix, basile, withdrawn]);
      },
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      verify: (bloc) {
        final ids = (bloc.state as VoteBallot).candidates.map((c) => c.id);
        expect(ids, unorderedEquals(['alix', 'zoe']));
      },
    );

    blocTest<VoteBloc, VoteState>(
      'the renewal starts off once someone turned it off',
      setUp: () => when(
        voteRepository.wantsRenewal,
      ).thenAnswer((_) async => false),
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      verify: (bloc) => expect((bloc.state as VoteBallot).renew, isFalse),
    );

    blocTest<VoteBloc, VoteState>(
      'a current renewal starts switched on, whatever this phone remembers',
      setUp: () {
        when(voteRepository.wantsRenewal).thenAnswer((_) async => false);
        when(voteRepository.getMyDay).thenAnswer(
          (_) async => const MyDay(
            votedRound1: false,
            votedRound2: false,
            renewing: true,
          ),
        );
      },
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      verify: (bloc) => expect((bloc.state as VoteBallot).renew, isTrue),
    );

    blocTest<VoteBloc, VoteState>(
      'no open round closes the ballot',
      setUp: () => when(
        todayRepository.getToday,
      ).thenAnswer((_) async => today()),
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      expect: () => const [VoteLoading(), VoteClosed()],
    );

    blocTest<VoteBloc, VoteState>(
      'a vote made from this phone is named',
      setUp: () {
        when(voteRepository.getMyDay).thenAnswer(
          (_) async => const MyDay(
            votedRound1: true,
            votedRound2: false,
            renewing: false,
          ),
        );
        when(
          () => voteRepository.getChoice(day: '2027-01-12', round: 1),
        ).thenAnswer((_) async => const CandidateChoice('alix'));
      },
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      expect: () => [
        const VoteLoading(),
        VoteAlreadyCast(round: 1, closesAt: '18:00', choice: alix),
      ],
    );

    blocTest<VoteBloc, VoteState>(
      'a blank vote made from this phone says so',
      setUp: () {
        when(voteRepository.getMyDay).thenAnswer(
          (_) async => const MyDay(
            votedRound1: true,
            votedRound2: false,
            renewing: false,
          ),
        );
        when(
          () => voteRepository.getChoice(day: '2027-01-12', round: 1),
        ).thenAnswer((_) async => const BlankChoice());
      },
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      expect: () => const [
        VoteLoading(),
        VoteAlreadyCast(round: 1, closesAt: '18:00', choice: null, blank: true),
      ],
    );

    blocTest<VoteBloc, VoteState>(
      'a vote made elsewhere stays unnamed',
      setUp: () {
        when(voteRepository.getMyDay).thenAnswer(
          (_) async => const MyDay(
            votedRound1: true,
            votedRound2: false,
            renewing: false,
          ),
        );
        when(
          () => voteRepository.getChoice(day: '2027-01-12', round: 1),
        ).thenAnswer((_) async => null);
      },
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      expect: () => const [
        VoteLoading(),
        VoteAlreadyCast(round: 1, closesAt: '18:00', choice: null),
      ],
    );

    blocTest<VoteBloc, VoteState>(
      'a failure can be retried',
      setUp: () => when(
        todayRepository.getToday,
      ).thenThrow(const ContentUnavailable()),
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      expect: () => const [VoteLoading(), VoteFailure()],
    );
  });

  group('the last vote', () {
    const signedIn = MyDay(
      votedRound1: false,
      votedRound2: false,
      renewing: false,
    );

    void lastIs(BallotChoice? choice) {
      when(
        () => voteRepository.getLastChoice(round: 1),
      ).thenAnswer((_) async => choice);
    }

    setUp(
      () => when(voteRepository.getMyDay).thenAnswer((_) async => signedIn),
    );

    blocTest<VoteBloc, VoteState>(
      'comes first, without being picked',
      setUp: () => lastIs(const CandidateChoice('alix')),
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      expect: () => [
        const VoteLoading(),
        ballot(lastChoice: const CandidateChoice('alix'), renew: true),
      ],
      verify: (bloc) {
        final state = bloc.state as VoteBallot;
        expect(state.lastCandidate, alix);
        expect(state.choice, isNull);
      },
    );

    blocTest<VoteBloc, VoteState>(
      'a blank vote comes first too',
      setUp: () => lastIs(const BlankChoice()),
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      expect: () => [
        const VoteLoading(),
        ballot(lastChoice: const BlankChoice(), renew: true),
      ],
      verify: (bloc) => expect((bloc.state as VoteBallot).lastCandidate, null),
    );

    blocTest<VoteBloc, VoteState>(
      'a withdrawn candidate is not offered',
      setUp: () => lastIs(const CandidateChoice('zoe')),
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      expect: () => [const VoteLoading(), ballot(renew: true)],
    );

    blocTest<VoteBloc, VoteState>(
      'nothing remembered offers nothing',
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      expect: () => [const VoteLoading(), ballot(renew: true)],
    );

    blocTest<VoteBloc, VoteState>(
      'is not offered without a session',
      setUp: () {
        lastIs(const CandidateChoice('alix'));
        when(voteRepository.getMyDay).thenAnswer((_) async => null);
      },
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      expect: () => [const VoteLoading(), ballot(renew: true)],
      verify: (_) => verifyNever(
        () => voteRepository.getLastChoice(round: any(named: 'round')),
      ),
    );

    blocTest<VoteBloc, VoteState>(
      'the duel offers none',
      setUp: () {
        lastIs(const CandidateChoice('alix'));
        when(todayRepository.getToday).thenAnswer(
          (_) async => today(open: openRound(round: 2), duel: duel),
        );
      },
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      verify: (bloc) {
        expect((bloc.state as VoteBallot).lastChoice, isNull);
        verifyNever(
          () => voteRepository.getLastChoice(round: any(named: 'round')),
        );
      },
    );
  });

  group('the ballot', () {
    blocTest<VoteBloc, VoteState>(
      'a tap picks a candidate and clears the problem',
      build: build,
      seed: () => ballot(problem: true),
      act: (bloc) => bloc.add(const VoteCandidatePicked('alix')),
      expect: () => [ballot(pickedId: 'alix')],
    );

    blocTest<VoteBloc, VoteState>(
      'a tap on the picked candidate lets it go',
      build: build,
      seed: () => ballot(pickedId: 'alix', problem: true),
      act: (bloc) => bloc.add(const VoteCandidatePicked('alix')),
      expect: () => [ballot()],
    );

    blocTest<VoteBloc, VoteState>(
      'a tap on another candidate moves the choice',
      build: build,
      seed: () => ballot(pickedId: 'alix'),
      act: (bloc) => bloc.add(const VoteCandidatePicked('basile')),
      expect: () => [ballot(pickedId: 'basile')],
    );

    blocTest<VoteBloc, VoteState>(
      'nothing can be picked while the vote is sent',
      build: build,
      seed: () => ballot(submitting: true),
      act: (bloc) => bloc.add(const VoteCandidatePicked('alix')),
      expect: () => const <VoteState>[],
    );

    blocTest<VoteBloc, VoteState>(
      'the renewal can be switched',
      build: build,
      seed: ballot,
      act: (bloc) => bloc.add(const VoteRenewalChanged(renew: true)),
      expect: () => [ballot(renew: true)],
    );

    blocTest<VoteBloc, VoteState>(
      'events are ignored outside the ballot',
      build: build,
      seed: () => const VoteClosed(),
      act: (bloc) => bloc
        ..add(const VoteCandidatePicked('alix'))
        ..add(const VoteRenewalChanged(renew: true))
        ..add(const VoteSubmitted())
        ..add(const VoteSignInFinished(signedIn: true)),
      expect: () => const <VoteState>[],
    );
  });

  group('submitting', () {
    blocTest<VoteBloc, VoteState>(
      'nothing is sent without a choice',
      build: build,
      seed: ballot,
      act: (bloc) => bloc.add(const VoteSubmitted()),
      expect: () => const <VoteState>[],
    );

    blocTest<VoteBloc, VoteState>(
      'a tap on the blank vote picks it and lets the candidate go',
      build: build,
      seed: () => ballot(pickedId: 'alix', problem: true),
      act: (bloc) => bloc.add(const VoteBlankPicked()),
      expect: () => [ballot(blankPicked: true)],
    );

    blocTest<VoteBloc, VoteState>(
      'a second tap on the blank vote lets it go',
      build: build,
      seed: () => ballot(blankPicked: true),
      act: (bloc) => bloc.add(const VoteBlankPicked()),
      expect: () => [ballot()],
    );

    blocTest<VoteBloc, VoteState>(
      'a candidate replaces the blank vote',
      build: build,
      seed: () => ballot(blankPicked: true),
      act: (bloc) => bloc.add(const VoteCandidatePicked('alix')),
      expect: () => [ballot(pickedId: 'alix')],
    );

    blocTest<VoteBloc, VoteState>(
      'the blank vote cannot be picked while the vote is sent',
      build: build,
      seed: () => ballot(submitting: true),
      act: (bloc) => bloc.add(const VoteBlankPicked()),
      expect: () => const <VoteState>[],
    );

    blocTest<VoteBloc, VoteState>(
      'a blank vote is sent as blank',
      setUp: () => when(
        () => voteRepository.vote(
          day: '2027-01-12',
          round: 1,
          choice: const BlankChoice(),
          renew: false,
        ),
      ).thenAnswer((_) async {}),
      build: build,
      seed: () => ballot(blankPicked: true),
      act: (bloc) => bloc.add(const VoteSubmitted()),
      expect: () => [
        ballot(blankPicked: true, submitting: true),
        const VoteDone(
          closesAt: '18:00',
          renewing: false,
          offersReminders: true,
        ),
      ],
    );

    blocTest<VoteBloc, VoteState>(
      'nothing is sent twice',
      build: build,
      seed: () => ballot(pickedId: 'alix', submitting: true),
      act: (bloc) => bloc.add(const VoteSubmitted()),
      expect: () => const <VoteState>[],
    );

    blocTest<VoteBloc, VoteState>(
      'a vote is sent with the renewal',
      setUp: () => when(
        () => voteRepository.vote(
          day: '2027-01-12',
          round: 1,
          choice: const CandidateChoice('alix'),
          renew: true,
        ),
      ).thenAnswer((_) async {}),
      build: build,
      seed: () => ballot(pickedId: 'alix', renew: true),
      act: (bloc) => bloc.add(const VoteSubmitted()),
      expect: () => [
        ballot(pickedId: 'alix', renew: true, submitting: true),
        const VoteDone(
          closesAt: '18:00',
          renewing: true,
          offersReminders: true,
          ballotName: 'Alix Moreau',
        ),
      ],
    );

    blocTest<VoteBloc, VoteState>(
      'a renewed vote programs its end on the phone',
      setUp: () {
        when(
          () => voteRepository.vote(
            day: '2027-01-12',
            round: 1,
            choice: const CandidateChoice('alix'),
            renew: true,
          ),
        ).thenAnswer((_) async {});
        when(voteRepository.getMyDay).thenAnswer(
          (_) async => MyDay(
            votedRound1: true,
            votedRound2: false,
            renewing: true,
            renewalEndsAt: DateTime.utc(2027, 1, 19, 19),
          ),
        );
      },
      build: build,
      seed: () => ballot(pickedId: 'alix', renew: true),
      act: (bloc) => bloc.add(const VoteSubmitted()),
      verify: (_) {
        verify(reminderRepository.askForRenewalEnd).called(1);
        verify(
          () => reminderRepository.syncRenewal(DateTime.utc(2027, 1, 19, 19)),
        ).called(1);
      },
    );

    blocTest<VoteBloc, VoteState>(
      'an unticked vote removes the end from the phone',
      setUp: () => when(
        () => voteRepository.vote(
          day: '2027-01-12',
          round: 1,
          choice: const CandidateChoice('alix'),
          renew: false,
        ),
      ).thenAnswer((_) async {}),
      build: build,
      seed: () => ballot(pickedId: 'alix'),
      act: (bloc) => bloc.add(const VoteSubmitted()),
      verify: (_) {
        verifyNever(reminderRepository.askForRenewalEnd);
        verify(() => reminderRepository.syncRenewal(null)).called(1);
      },
    );

    blocTest<VoteBloc, VoteState>(
      'a server that fails after the vote changes nothing',
      setUp: () {
        when(
          () => voteRepository.vote(
            day: '2027-01-12',
            round: 1,
            choice: const CandidateChoice('alix'),
            renew: true,
          ),
        ).thenAnswer((_) async {});
        when(voteRepository.getMyDay).thenThrow(const VoteUnavailable());
      },
      build: build,
      seed: () => ballot(pickedId: 'alix', renew: true),
      act: (bloc) => bloc.add(const VoteSubmitted()),
      skip: 1,
      expect: () => const [
        VoteDone(
          closesAt: '18:00',
          renewing: true,
          offersReminders: true,
          ballotName: 'Alix Moreau',
        ),
      ],
      verify: (_) => verifyNever(() => reminderRepository.syncRenewal(any())),
    );

    blocTest<VoteBloc, VoteState>(
      'reminders already on are not offered again',
      setUp: () {
        when(reminderRepository.isEnabled).thenAnswer((_) async => true);
        when(
          () => voteRepository.vote(
            day: '2027-01-12',
            round: 1,
            choice: const CandidateChoice('alix'),
            renew: false,
          ),
        ).thenAnswer((_) async {});
      },
      build: build,
      seed: () => ballot(pickedId: 'alix'),
      act: (bloc) => bloc.add(const VoteSubmitted()),
      skip: 1,
      expect: () => const [
        VoteDone(
          closesAt: '18:00',
          renewing: false,
          offersReminders: false,
          ballotName: 'Alix Moreau',
        ),
      ],
    );

    blocTest<VoteBloc, VoteState>(
      'no session asks to sign in',
      setUp: () => voteAnswers(const SessionRequired()),
      build: build,
      seed: () => ballot(pickedId: 'alix'),
      act: (bloc) => bloc.add(const VoteSubmitted()),
      expect: () => [
        ballot(pickedId: 'alix', submitting: true),
        ballot(pickedId: 'alix', signInNeeded: true),
      ],
    );

    blocTest<VoteBloc, VoteState>(
      'a signed-in person votes at once',
      setUp: () => when(
        () => voteRepository.vote(
          day: '2027-01-12',
          round: 1,
          choice: const CandidateChoice('alix'),
          renew: false,
        ),
      ).thenAnswer((_) async {}),
      build: build,
      seed: () => ballot(pickedId: 'alix', signInNeeded: true),
      act: (bloc) => bloc.add(const VoteSignInFinished(signedIn: true)),
      expect: () => [
        ballot(pickedId: 'alix', submitting: true),
        const VoteDone(
          closesAt: '18:00',
          renewing: false,
          offersReminders: true,
          ballotName: 'Alix Moreau',
        ),
      ],
    );

    blocTest<VoteBloc, VoteState>(
      'a renewal turned off before the sign-in stops, even a current one',
      setUp: () {
        when(voteRepository.getMyDay).thenAnswer(
          (_) async => const MyDay(
            votedRound1: false,
            votedRound2: false,
            renewing: true,
          ),
        );
        when(
          () => voteRepository.vote(
            day: '2027-01-12',
            round: 1,
            choice: const CandidateChoice('alix'),
            renew: false,
          ),
        ).thenAnswer((_) async {});
      },
      build: build,
      seed: () => ballot(pickedId: 'alix', signInNeeded: true),
      act: (bloc) => bloc.add(const VoteSignInFinished(signedIn: true)),
      expect: () => [
        ballot(pickedId: 'alix', submitting: true),
        const VoteDone(
          closesAt: '18:00',
          renewing: false,
          offersReminders: true,
          ballotName: 'Alix Moreau',
        ),
      ],
    );

    blocTest<VoteBloc, VoteState>(
      'a box ticked before the sign-in stays ticked',
      setUp: () => when(
        () => voteRepository.vote(
          day: '2027-01-12',
          round: 1,
          choice: const CandidateChoice('alix'),
          renew: true,
        ),
      ).thenAnswer((_) async {}),
      build: build,
      seed: () => ballot(pickedId: 'alix', renew: true, signInNeeded: true),
      act: (bloc) => bloc.add(const VoteSignInFinished(signedIn: true)),
      expect: () => [
        ballot(pickedId: 'alix', renew: true, submitting: true),
        const VoteDone(
          closesAt: '18:00',
          renewing: true,
          offersReminders: true,
          ballotName: 'Alix Moreau',
        ),
      ],
    );

    blocTest<VoteBloc, VoteState>(
      'giving up on the sign-in keeps the ballot',
      build: build,
      seed: () => ballot(pickedId: 'alix', signInNeeded: true),
      act: (bloc) => bloc.add(const VoteSignInFinished(signedIn: false)),
      expect: () => [ballot(pickedId: 'alix')],
    );

    blocTest<VoteBloc, VoteState>(
      'an unreachable server can be retried',
      setUp: () => voteAnswers(const VoteUnavailable()),
      build: build,
      seed: () => ballot(pickedId: 'alix'),
      act: (bloc) => bloc.add(const VoteSubmitted()),
      expect: () => [
        ballot(pickedId: 'alix', submitting: true),
        ballot(pickedId: 'alix', problem: true),
      ],
    );

    blocTest<VoteBloc, VoteState>(
      'a vote from another phone ends the ballot',
      setUp: () => voteAnswers(const VoteRefused(VoteRefusal.alreadyVoted)),
      build: build,
      seed: () => ballot(pickedId: 'alix'),
      act: (bloc) => bloc.add(const VoteSubmitted()),
      expect: () => [
        ballot(pickedId: 'alix', submitting: true),
        const VoteAlreadyCast(round: 1, closesAt: '18:00', choice: null),
      ],
    );

    blocTest<VoteBloc, VoteState>(
      'a round that just closed ends the ballot',
      setUp: () => voteAnswers(const VoteRefused(VoteRefusal.roundClosed)),
      build: build,
      seed: () => ballot(pickedId: 'alix'),
      act: (bloc) => bloc.add(const VoteSubmitted()),
      expect: () => [
        ballot(pickedId: 'alix', submitting: true),
        const VoteClosed(),
      ],
    );

    blocTest<VoteBloc, VoteState>(
      'a candidate who left the ballot shows a problem',
      setUp: () => voteAnswers(const VoteRefused(VoteRefusal.notAllowed)),
      build: build,
      seed: () => ballot(pickedId: 'alix'),
      act: (bloc) => bloc.add(const VoteSubmitted()),
      expect: () => [
        ballot(pickedId: 'alix', submitting: true),
        ballot(pickedId: 'alix', problem: true),
      ],
    );
  });

  group('a browser that went back from the sign-in', () {
    blocTest<VoteBloc, VoteState>(
      'opens it once, not twice',
      setUp: () => voteAnswers(const SessionRequired()),
      build: build,
      seed: () => ballot(pickedId: 'alix', signInNeeded: true),
      act: (bloc) => bloc.add(const VoteSubmitted()),
      expect: () => [
        ballot(pickedId: 'alix', submitting: true),
        ballot(pickedId: 'alix', signInNeeded: true),
      ],
    );

    blocTest<VoteBloc, VoteState>(
      'sends nothing for a candidate that was only tapped since',
      build: build,
      seed: () => ballot(blankPicked: true, signInNeeded: true),
      act: (bloc) => bloc
        ..add(const VoteCandidatePicked('alix'))
        ..add(const VoteSignInFinished(signedIn: true)),
      expect: () => [ballot(pickedId: 'alix')],
      verify: (_) => verifyNever(
        () => voteRepository.vote(
          day: any(named: 'day'),
          round: any(named: 'round'),
          choice: any(named: 'choice'),
          renew: any(named: 'renew'),
        ),
      ),
    );

    blocTest<VoteBloc, VoteState>(
      'any change of the ballot drops the sign-in that was asked',
      build: build,
      seed: () => ballot(pickedId: 'alix', signInNeeded: true),
      act: (bloc) => bloc.add(const VoteRenewalChanged(renew: true)),
      expect: () => [ballot(pickedId: 'alix', renew: true)],
    );

    blocTest<VoteBloc, VoteState>(
      'a second tap on the candidate drops it too',
      build: build,
      seed: () => ballot(pickedId: 'alix', signInNeeded: true),
      act: (bloc) => bloc.add(const VoteCandidatePicked('alix')),
      expect: () => [ballot()],
    );

    blocTest<VoteBloc, VoteState>(
      'so does the blank vote',
      build: build,
      seed: () => ballot(pickedId: 'alix', signInNeeded: true),
      act: (bloc) => bloc.add(const VoteBlankPicked()),
      expect: () => [ballot(blankPicked: true)],
    );
  });

  group('a ballot left open past its closing', () {
    VoteBallot yesterday() {
      return VoteBallot(
        day: '2027-01-11',
        round: 1,
        closesAt: '18:00',
        deadline: serverNow,
        candidates: [alix],
        pickedId: 'alix',
      );
    }

    tearDown(
      () => verifyNever(
        () => voteRepository.vote(
          day: any(named: 'day'),
          round: any(named: 'round'),
          choice: any(named: 'choice'),
          renew: any(named: 'renew'),
        ),
      ),
    );

    blocTest<VoteBloc, VoteState>(
      'is replaced by the ballot of now, with nothing picked',
      build: build,
      seed: yesterday,
      act: (bloc) => bloc.add(const VoteSubmitted()),
      expect: () => [const VoteLoading(), ballot(renew: true)],
    );

    blocTest<VoteBloc, VoteState>(
      'says that the round is closed until the next one opens',
      setUp: () => when(todayRepository.getToday).thenAnswer(
        (_) async => today(open: openRound(closes: serverNow)),
      ),
      build: build,
      seed: yesterday,
      act: (bloc) => bloc.add(const VoteSubmitted()),
      expect: () => const [VoteLoading(), VoteClosed()],
    );
  });

  group('on the website', () {
    VoteBloc buildWeb() {
      return VoteBloc(
        todayRepository: todayRepository,
        candidateRepository: candidateRepository,
        voteRepository: voteRepository,
        now: () => serverNow,
        random: ZeroRandom(),
      );
    }

    const renewing = MyDay(
      votedRound1: false,
      votedRound2: false,
      renewing: true,
    );
    const done = VoteDone(
      closesAt: '18:00',
      renewing: false,
      offersReminders: false,
      ballotName: 'Alix Moreau',
    );

    void voteWorks() {
      when(
        () => voteRepository.vote(
          day: '2027-01-12',
          round: 1,
          choice: const CandidateChoice('alix'),
          renew: false,
        ),
      ).thenAnswer((_) async {});
    }

    tearDown(() => verifyZeroInteractions(reminderRepository));

    blocTest<VoteBloc, VoteState>(
      'a renewal started in the app is not offered',
      setUp: () =>
          when(voteRepository.getMyDay).thenAnswer((_) async => renewing),
      build: buildWeb,
      act: (bloc) => bloc.add(const VoteStarted()),
      expect: () => [const VoteLoading(), ballot()],
    );

    blocTest<VoteBloc, VoteState>(
      'a vote renews nothing and offers no reminder',
      setUp: voteWorks,
      build: buildWeb,
      seed: () => ballot(pickedId: 'alix'),
      act: (bloc) => bloc.add(const VoteSubmitted()),
      expect: () => [ballot(pickedId: 'alix', submitting: true), done],
    );

    blocTest<VoteBloc, VoteState>(
      'the vote goes on after the sign-in, whatever runs in the app',
      setUp: () {
        voteWorks();
        when(voteRepository.getMyDay).thenAnswer((_) async => renewing);
      },
      build: buildWeb,
      seed: () => ballot(pickedId: 'alix', signInNeeded: true),
      act: (bloc) => bloc.add(const VoteSignInFinished(signedIn: true)),
      expect: () => [ballot(pickedId: 'alix', submitting: true), done],
    );

    blocTest<VoteBloc, VoteState>(
      'says that it is closed at the opening',
      setUp: () =>
          when(voteRepository.getMyDay).thenThrow(const WebVoteClosed()),
      build: buildWeb,
      act: (bloc) => bloc.add(const VoteStarted()),
      expect: () => const [VoteLoading(), VoteWebClosed()],
    );

    blocTest<VoteBloc, VoteState>(
      'says that it closed before the vote',
      setUp: () => voteAnswers(const WebVoteClosed()),
      build: buildWeb,
      seed: () => ballot(pickedId: 'alix'),
      act: (bloc) => bloc.add(const VoteSubmitted()),
      expect: () => [
        ballot(pickedId: 'alix', submitting: true),
        const VoteWebClosed(),
      ],
    );
  });

  group('the offer of reminders', () {
    const offered = VoteDone(
      closesAt: '18:00',
      renewing: true,
      offersReminders: true,
    );

    blocTest<VoteBloc, VoteState>(
      'asks the phone, then goes away',
      build: build,
      seed: () => offered,
      act: (bloc) => bloc.add(const VoteRemindersRequested()),
      expect: () => const [
        VoteDone(closesAt: '18:00', renewing: true, offersReminders: false),
      ],
      verify: (_) => verify(reminderRepository.enable).called(1),
    );

    blocTest<VoteBloc, VoteState>(
      'a refusal needs no comment',
      setUp: () => when(
        reminderRepository.enable,
      ).thenAnswer((_) async => false),
      build: build,
      seed: () => offered,
      act: (bloc) => bloc.add(const VoteRemindersRequested()),
      expect: () => const [
        VoteDone(closesAt: '18:00', renewing: true, offersReminders: false),
      ],
    );

    blocTest<VoteBloc, VoteState>(
      'means nothing outside the last screen',
      build: build,
      seed: ballot,
      act: (bloc) => bloc.add(const VoteRemindersRequested()),
      expect: () => const <VoteState>[],
      verify: (_) => verifyNever(reminderRepository.enable),
    );
  });

  test('a ballot keeps its candidates and its deadline when copied', () {
    final copy = ballot(
      lastChoice: const CandidateChoice('alix'),
    ).copyWith(pickedId: 'alix');

    expect(copy.candidates, <Candidate>[alix]);
    expect(copy.lastChoice, const CandidateChoice('alix'));
    expect(copy.deadline, deadline);
    expect(copy.day, '2027-01-12');
  });

  test('a vote already cast differs by each of its values', () {
    final cast = VoteAlreadyCast(round: 1, closesAt: '18:00', choice: alix);

    expect(
      cast,
      VoteAlreadyCast(round: 1, closesAt: '18:00', choice: alix),
    );
    expect(
      [
        VoteAlreadyCast(round: 2, closesAt: '18:00', choice: alix),
        VoteAlreadyCast(round: 1, closesAt: '20:00', choice: alix),
        VoteAlreadyCast(round: 1, closesAt: '18:00', choice: basile),
        VoteAlreadyCast(
          round: 1,
          closesAt: '18:00',
          choice: alix,
          blank: true,
        ),
      ],
      everyElement(isNot(cast)),
    );
  });

  test('a ballot built without the switch renews nothing', () {
    const ballot = VoteBallot(
      day: '2027-01-12',
      round: 1,
      closesAt: '18:00',
      deadline: null,
      candidates: [],
    );

    expect(ballot.renew, isFalse);
  });

  group('a renewal running at the duel', () {
    const renewing = MyDay(
      votedRound1: true,
      votedRound2: false,
      renewing: true,
    );

    VoteBallot duelBallot({bool renew = true, bool submitting = false}) {
      return VoteBallot(
        day: '2027-01-12',
        round: 2,
        closesAt: '20:00',
        deadline: deadline,
        candidates: [alix],
        pickedId: 'alix',
        renew: renew,
        renewalRunning: true,
        submitting: submitting,
      );
    }

    blocTest<VoteBloc, VoteState>(
      'the duel knows it keeps the renewal',
      setUp: () {
        when(todayRepository.getToday).thenAnswer(
          (_) async => today(open: openRound(round: 2), duel: duel),
        );
        when(voteRepository.getMyDay).thenAnswer((_) async => renewing);
      },
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      verify: (bloc) {
        final ballot = bloc.state as VoteBallot;
        expect(ballot.renewalRunning, isTrue);
        expect(ballot.keepsRenewal, isTrue);
      },
    );

    blocTest<VoteBloc, VoteState>(
      'the first round changes the renewal, it does not keep it',
      setUp: () => when(voteRepository.getMyDay).thenAnswer(
        (_) async => const MyDay(
          votedRound1: false,
          votedRound2: false,
          renewing: true,
        ),
      ),
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      verify: (bloc) {
        final ballot = bloc.state as VoteBallot;
        expect(ballot.renewalRunning, isTrue);
        expect(ballot.keepsRenewal, isFalse);
      },
    );

    blocTest<VoteBloc, VoteState>(
      'without a renewal, the duel starts one',
      setUp: () => when(todayRepository.getToday).thenAnswer(
        (_) async => today(open: openRound(round: 2), duel: duel),
      ),
      build: build,
      act: (bloc) => bloc.add(const VoteStarted()),
      verify: (bloc) {
        expect((bloc.state as VoteBallot).keepsRenewal, isFalse);
      },
    );

    for (final renew in [true, false]) {
      blocTest<VoteBloc, VoteState>(
        'the vote says the renewal is extended: $renew',
        setUp: () {
          when(
            () => voteRepository.vote(
              day: '2027-01-12',
              round: 2,
              choice: const CandidateChoice('alix'),
              renew: renew,
            ),
          ).thenAnswer((_) async {});
          when(voteRepository.getMyDay).thenAnswer((_) async => renewing);
        },
        build: build,
        seed: () => duelBallot(renew: renew),
        act: (bloc) => bloc.add(const VoteSubmitted()),
        expect: () => [
          duelBallot(renew: renew, submitting: true),
          VoteDone(
            closesAt: '20:00',
            renewing: renew,
            extendsRenewal: renew,
            offersReminders: true,
            ballotName: alix.name,
          ),
        ],
      );
    }
  });
}
