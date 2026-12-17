import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:votidien/data/models/today_api_model.dart';

const _timeout = Duration(seconds: 15);

class VoteApiException implements Exception {
  const VoteApiException(this.statusCode, {this.code});

  final int statusCode;

  /// The name that the server gives to this refusal.
  final String? code;

  bool get isWebClosed => code == 'web_closed';
}

/// Talks to the voting server. Only the sign-in and the vote go through here.
///
/// The app sends its session as a token. The website sends none: its session
/// is in a cookie, which the browser adds by itself.
class VoteApiClient {
  VoteApiClient({
    required this._baseUrl,
    required this._httpClient,
    Duration timeout = _timeout,
  }) : _timeoutAfter = timeout;

  final Uri _baseUrl;
  final http.Client _httpClient;
  final Duration _timeoutAfter;

  /// The page of the voting server where somebody without the app erases
  /// their votes.
  Uri get erasurePage => _baseUrl.resolve('/suppression');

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
      throw VoteApiException(response.statusCode, code: _codeOf(response));
    }
    return response;
  }

  /// Null when something else than the voting server answered.
  String? _codeOf(http.Response response) {
    try {
      return switch (jsonDecode(response.body)) {
        {'error': final String code} => code,
        _ => null,
      };
    } on FormatException {
      return null;
    }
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
    final response = await _postSignIn(provider, idToken, challenge, proof);
    return _decode(response)['token'] as String;
  }

  /// The same exchange from the website: the session only comes as a cookie.
  Future<void> signInFromWeb({
    required String provider,
    required String idToken,
    required String challenge,
    required Map<String, String> proof,
  }) async {
    await _postSignIn(provider, idToken, challenge, proof);
  }

  Future<http.Response> _postSignIn(
    String provider,
    String idToken,
    String challenge,
    Map<String, String> proof,
  ) {
    return _post(
      '/v1/auth',
      body: {
        'provider': provider,
        'idToken': idToken,
        'challenge': challenge,
        'proof': proof,
      },
    );
  }

  Future<MyDayApiModel> fetchMyDay(String? token) async {
    final response = await _checked(
      _httpClient.get(
        _baseUrl.resolve('/v1/me/today'),
        headers: _headers(token),
      ),
    );
    return MyDayApiModel.fromJson(_decode(response));
  }

  /// A null [candidateId] is a blank vote. A null [renew] leaves a running
  /// renewal as it was.
  Future<void> vote({
    required String? token,
    required int round,
    required String? candidateId,
    required bool? renew,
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
