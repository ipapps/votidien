import 'dart:convert';
import 'dart:io';

import 'package:votidien/data/repositories/session_repository.dart';
import 'package:votidien/data/services/secure_store.dart';
import 'package:votidien/data/services/vote_api_client.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/ballot_choice.dart';
import 'package:votidien/domain/models/today.dart';

/// What the ballot needs, in the app and on the website.
abstract interface class BallotRepository {
  /// What the voter has done today, or null without a session.
  ///
  /// Throws [VoteUnavailable] if the server cannot answer, and
  /// [WebVoteClosed] on the website alone.
  Future<MyDay?> getMyDay();

  /// Throws [SessionRequired], [VoteRefused] or [VoteUnavailable], and
  /// [WebVoteClosed] on the website alone.
  Future<void> vote({
    required String day,
    required int round,
    required BallotChoice choice,
    required bool renew,
  });

  /// The choice made here for this round today.
  Future<BallotChoice?> getChoice({required String day, required int round});

  /// The last choice made here for this round, whatever its day.
  Future<BallotChoice?> getLastChoice({required int round});

  /// Whether the switch of the ballot starts on: yes, until someone turns it
  /// off here.
  Future<bool> wantsRenewal();
}

/// What a refused vote means for the ballot.
Exception voteFailureOf(VoteApiException error) {
  return switch (error.statusCode) {
    HttpStatus.conflict => const VoteRefused(VoteRefusal.alreadyVoted),
    HttpStatus.forbidden => const VoteRefused(VoteRefusal.roundClosed),
    HttpStatus.badRequest => const VoteRefused(VoteRefusal.notAllowed),
    _ => const VoteUnavailable(),
  };
}

String _choiceKey(int round) => 'choice_round_$round';

/// Written when someone turns the renewal off, gone when they turn it on.
const _refusalKey = 'renewal_refused';

class VoteRepository implements BallotRepository {
  VoteRepository({
    required this._session,
    required this._apiClient,
    required this._store,
  });

  final SessionRepository _session;
  final VoteApiClient _apiClient;
  final SecureStore _store;

  Future<String> _requireToken() async {
    final token = await _session.readToken();
    return token ?? (throw const SessionRequired());
  }

  /// Runs [call], and turns a refused session into [SessionRequired].
  Future<T> _withSession<T>(Future<T> Function(String token) call) async {
    final token = await _requireToken();
    try {
      return await call(token);
    } on VoteApiException catch (error) {
      if (error.statusCode == HttpStatus.unauthorized) {
        await _session.clearSession();
        throw const SessionRequired();
      }
      rethrow;
    }
  }

  @override
  Future<MyDay?> getMyDay() async {
    try {
      return await _withSession(
        (token) async => (await _apiClient.fetchMyDay(token)).myDay,
      );
    } on SessionRequired {
      return null;
    } on Exception {
      throw const VoteUnavailable();
    }
  }

  @override
  Future<void> vote({
    required String day,
    required int round,
    required BallotChoice choice,
    required bool renew,
  }) async {
    // Only the first round has the switch, so only its answer is kept.
    final switched = round == 1;
    // Before the answer, which may get lost after the server took the vote.
    if (switched && !renew) await _keepRefusal(refused: true);
    try {
      await _withSession(
        (token) => _apiClient.vote(
          token: token,
          round: round,
          candidateId: choice.candidateIdOrNull,
          renew: renew,
        ),
      );
    } on VoteApiException catch (error) {
      throw voteFailureOf(error);
    } on SessionRequired {
      rethrow;
    } on Exception {
      throw const VoteUnavailable();
    }
    await _keepChoice(day, round, choice);
    if (switched && renew) await _keepRefusal(refused: false);
  }

  /// The vote is in: a phone that cannot keep the choice only loses it at the
  /// top of the next ballot.
  Future<void> _keepChoice(String day, int round, BallotChoice choice) async {
    try {
      await _store.write(
        _choiceKey(round),
        jsonEncode(switch (choice) {
          CandidateChoice(:final candidateId) => {
            'day': day,
            'candidate': candidateId,
          },
          BlankChoice() => {'day': day, 'blank': true},
        }),
      );
    } on Exception {
      return;
    }
  }

  /// It only sets how the switch starts: no failure here may stop a vote.
  Future<void> _keepRefusal({required bool refused}) async {
    try {
      await (refused
          ? _store.write(_refusalKey, 'true')
          : _store.delete(_refusalKey));
    } on Exception {
      return;
    }
  }

  /// Unreadable, a refusal may be there: the switch then starts off.
  @override
  Future<bool> wantsRenewal() async {
    try {
      return await _store.read(_refusalKey) == null;
    } on Exception {
      return false;
    }
  }

  /// Each round keeps a single value, overwritten at every vote: no journey
  /// is ever stored on this phone.
  @override
  Future<BallotChoice?> getChoice({
    required String day,
    required int round,
  }) async {
    return _decode(
      await _store.read(_choiceKey(round)),
      keep: (storedDay) => storedDay == day,
    );
  }

  /// The ballot offers it first. Unreadable, it is simply not offered.
  @override
  Future<BallotChoice?> getLastChoice({required int round}) async {
    try {
      return _decode(await _store.read(_choiceKey(round)), keep: (_) => true);
    } on Exception {
      return null;
    }
  }

  BallotChoice? _decode(
    String? stored, {
    required bool Function(String day) keep,
  }) {
    if (stored == null) return null;
    return switch (jsonDecode(stored)) {
      {'day': final String day, 'candidate': final String candidate}
          when keep(day) =>
        CandidateChoice(candidate),
      {'day': final String day, 'blank': true} when keep(day) =>
        const BlankChoice(),
      _ => null,
    };
  }

  /// Throws [SessionRequired] or [VoteUnavailable].
  Future<void> stopRenewal() async {
    try {
      await _withSession(_apiClient.stopRenewal);
    } on SessionRequired {
      rethrow;
    } on Exception {
      throw const VoteUnavailable();
    }
    await _keepRefusal(refused: true);
  }

  /// Erases the votes on the server, then everything on this phone, the
  /// session last: if the phone fails, the session lets the person try again.
  ///
  /// Throws [SessionRequired] or [VoteUnavailable].
  Future<void> forgetMe() async {
    try {
      await _withSession(_apiClient.forgetMe);
      await _store.delete(_choiceKey(1));
      await _store.delete(_choiceKey(2));
      await _store.delete(_refusalKey);
      await _session.clearSession();
    } on SessionRequired {
      rethrow;
    } on Exception {
      throw const VoteUnavailable();
    }
  }
}
