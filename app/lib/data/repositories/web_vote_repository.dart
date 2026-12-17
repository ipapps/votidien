import 'dart:io';

import 'package:votidien/data/repositories/vote_repository.dart';
import 'package:votidien/data/repositories/web_session_repository.dart';
import 'package:votidien/data/services/vote_api_client.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/ballot_choice.dart';
import 'package:votidien/domain/models/today.dart';

/// The vote from the website. A browser may be shared, so the choice, which is
/// an opinion, is only remembered until the session or the page closes.
class WebVoteRepository implements BallotRepository {
  WebVoteRepository({required this._session, required this._apiClient});

  final WebSessionRepository _session;
  final VoteApiClient _apiClient;
  final Map<int, (String, BallotChoice)> _choices = {};

  Future<T> _withSession<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on VoteApiException catch (error) {
      if (error.isWebClosed) throw const WebVoteClosed();
      if (error.statusCode == HttpStatus.unauthorized) {
        _session.mayBeOpen = false;
        _choices.clear();
        throw const SessionRequired();
      }
      rethrow;
    }
  }

  /// Always asks the server, even without a session: it also says whether the
  /// website is closed.
  @override
  Future<MyDay?> getMyDay() async {
    try {
      final myDay = await _withSession(
        () async => (await _apiClient.fetchMyDay(null)).myDay,
      );
      _session.mayBeOpen = true;
      return myDay;
    } on SessionRequired {
      return null;
    } on WebVoteClosed {
      rethrow;
    } on Exception {
      throw const VoteUnavailable();
    }
  }

  @override
  Future<void> vote({
    required String day,
    required int round,
    required BallotChoice choice,
    required bool? renew,
  }) async {
    if (!_session.mayBeOpen) throw const SessionRequired();
    try {
      await _withSession(
        () => _apiClient.vote(
          token: null,
          round: round,
          candidateId: choice.candidateIdOrNull,
          renew: renew,
        ),
      );
    } on VoteApiException catch (error) {
      throw voteFailureOf(error);
    } on SessionRequired {
      rethrow;
    } on WebVoteClosed {
      rethrow;
    } on Exception {
      throw const VoteUnavailable();
    }
    _choices[round] = (day, choice);
  }

  @override
  Future<BallotChoice?> getChoice({
    required String day,
    required int round,
  }) async {
    return switch (_choices[round]) {
      (final votedOn, final choice) when votedOn == day => choice,
      _ => null,
    };
  }

  @override
  Future<BallotChoice?> getLastChoice({required int round}) async {
    return _choices[round]?.$2;
  }

  /// The website renews nothing.
  @override
  Future<bool> wantsRenewal() async => false;
}
