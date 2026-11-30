import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:votidien/data/models/today_api_model.dart';

const _timeout = Duration(seconds: 15);

class VoteApiException implements Exception {
  const VoteApiException(this.statusCode);

  final int statusCode;
}

/// Talks to the voting server. Only the sign-in and the vote go through here.
class VoteApiClient {
  VoteApiClient({
    required this._baseUrl,
    required this._httpClient,
    Duration timeout = _timeout,
  }) : _timeoutAfter = timeout;

  final Uri _baseUrl;
  final http.Client _httpClient;
  final Duration _timeoutAfter;

  Map<String, String> _headers(String? token) {
    return {
      HttpHeaders.contentTypeHeader: 'application/json',
      if (token != null) HttpHeaders.authorizationHeader: 'Bearer $token',
    };
  }

  Future<http.Response> _post(
    String path, {
    String? token,
    Map<String, Object?> body = const {},
  }) async {
    return _checked(
      _httpClient.post(
        _baseUrl.resolve(path),
        headers: _headers(token),
        body: jsonEncode(body),
      ),
    );
  }

  /// Gives up on a server that stays silent, so a peak never freezes a screen.
  Future<http.Response> _checked(Future<http.Response> request) async {
    final response = await request.timeout(_timeoutAfter);
    if (response.statusCode >= HttpStatus.badRequest) {
      throw VoteApiException(response.statusCode);
    }
    return response;
  }

  Map<String, dynamic> _decode(http.Response response) {
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  Future<String> fetchChallenge() async {
    final response = await _post('/v1/auth/challenge');
    return _decode(response)['challenge'] as String;
  }

  /// Exchanges a Google or Apple token and a device proof for a session.
  Future<String> signIn({
    required String provider,
    required String idToken,
    required String challenge,
    required Map<String, String> proof,
  }) async {
    final response = await _post(
      '/v1/auth',
      body: {
        'provider': provider,
        'idToken': idToken,
        'challenge': challenge,
        'proof': proof,
      },
    );
    return _decode(response)['token'] as String;
  }

  Future<MyDayApiModel> fetchMyDay(String token) async {
    final response = await _checked(
      _httpClient.get(
        _baseUrl.resolve('/v1/me/today'),
        headers: _headers(token),
      ),
    );
    return MyDayApiModel.fromJson(_decode(response));
  }

  /// A null [candidateId] is a blank vote.
  Future<void> vote({
    required String token,
    required int round,
    required String? candidateId,
    required bool renew,
  }) async {
    await _post(
      '/v1/vote',
      token: token,
      body: {
        'round': round,
        if (candidateId == null) 'blank': true else 'candidateId': candidateId,
        'renew': renew,
      },
    );
  }

  Future<void> _delete(String path, String token) async {
    await _checked(
      _httpClient.delete(_baseUrl.resolve(path), headers: _headers(token)),
    );
  }

  Future<void> stopRenewal(String token) {
    return _delete('/v1/me/reconduction', token);
  }

  Future<void> forgetMe(String token) => _delete('/v1/me', token);
}
