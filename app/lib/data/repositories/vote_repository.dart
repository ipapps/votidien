import 'dart:convert';
import 'dart:io';

import 'package:votidien/data/repositories/session_repository.dart';
import 'package:votidien/data/services/secure_store.dart';
import 'package:votidien/data/services/vote_api_client.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/ballot_choice.dart';
import 'package:votidien/domain/models/today.dart';

String _choiceKey(int round) => 'choice_round_$round';

class VoteRepository {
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

  /// What the voter has done today, or null without a session.
  ///
  /// Throws [VoteUnavailable] if the server cannot answer.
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

  /// Throws [SessionRequired], [VoteRefused] or [VoteUnavailable].
  Future<void> vote({
    required String day,
    required int round,
    required BallotChoice choice,
    required bool renew,
  }) async {
    try {
      await _withSession(
        (token) => _apiClient.vote(
          token: token,
          round: round,
          candidateId: switch (choice) {
            CandidateChoice(:final candidateId) => candidateId,
            BlankChoice() => null,
          },
          renew: renew,
        ),
      );
    } on VoteApiException catch (error) {
      throw switch (error.statusCode) {
        HttpStatus.conflict => const VoteRefused(VoteRefusal.alreadyVoted),
        HttpStatus.forbidden => const VoteRefused(VoteRefusal.roundClosed),
        HttpStatus.badRequest => const VoteRefused(VoteRefusal.notAllowed),
        _ => const VoteUnavailable(),
      };
    } on SessionRequired {
      rethrow;
    } on Exception {
      throw const VoteUnavailable();
    }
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
  }

  /// The choice made on this phone for this round today. Each round keeps a
  /// single value, overwritten at every vote: no journey is ever stored here.
  Future<BallotChoice?> getChoice({
    required String day,
    required int round,
  }) async {
    return _decode(
      await _store.read(_choiceKey(round)),
      keep: (storedDay) => storedDay == day,
    );
  }

  /// The last choice made on this phone for this round, whatever its day, so
  /// the ballot can offer it first. Unreadable, it is simply not offered.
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
  }

  /// Erases the votes on the server, then everything on this phone.
  ///
  /// Throws [SessionRequired] or [VoteUnavailable].
  Future<void> forgetMe() async {
    try {
      await _withSession(_apiClient.forgetMe);
    } on SessionRequired {
      rethrow;
    } on Exception {
      throw const VoteUnavailable();
    }
    await _session.clearSession();
    await _store.delete(_choiceKey(1));
    await _store.delete(_choiceKey(2));
  }
}
