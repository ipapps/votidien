import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:votidien/data/models/candidate_api_model.dart';
import 'package:votidien/data/models/results_api_model.dart';
import 'package:votidien/data/models/shifts_api_model.dart';
import 'package:votidien/data/models/today_api_model.dart';

const _timeout = Duration(seconds: 15);

class PublicFileException implements Exception {
  const PublicFileException(this.statusCode);

  final int statusCode;
}

/// Reads the public files from the CDN. Nothing here identifies anybody.
class PublicFilesClient {
  PublicFilesClient({
    required Uri baseUrl,
    required this._httpClient,
    required this._now,
    Duration timeout = _timeout,
  }) : filesUrl = baseUrl.resolve('v1/'),
       _timeoutAfter = timeout;

  /// Where the relative paths of the public files start.
  final Uri filesUrl;
  final http.Client _httpClient;
  final DateTime Function() _now;
  final Duration _timeoutAfter;

  Future<http.Response> _get(String path) async {
    final response = await _httpClient
        .get(filesUrl.resolve(path))
        .timeout(_timeoutAfter);
    if (response.statusCode != HttpStatus.ok) {
      throw PublicFileException(response.statusCode);
    }
    return response;
  }

  /// The bytes are decoded by hand: without a charset, `response.body` would
  /// read them as Latin-1 and break every accent.
  Map<String, dynamic> _decode(http.Response response) {
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _getJson(String path) async {
    return _decode(await _get(path));
  }

  Future<List<CandidateApiModel>> fetchCandidates() async {
    final body = await _getJson('candidates.json');
    return (body['candidates'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(CandidateApiModel.fromJson)
        .toList();
  }

  Future<TodayApiModel> fetchToday() async {
    final response = await _get('today.json');
    final date = response.headers[HttpHeaders.dateHeader];
    return TodayApiModel.fromJson(
      _decode(response),
      serverTime: date == null ? _now() : HttpDate.parse(date),
    );
  }

  Future<LiveApiModel> fetchLive() async {
    return LiveApiModel.fromJson(await _getJson('live.json'));
  }

  Future<List<DayResultApiModel>> fetchHistory() async {
    final body = await _getJson('history.json');
    return (body['days'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(DayResultApiModel.fromJson)
        .toList();
  }

  Future<DayVotesApiModel> fetchDay(String day) async {
    return DayVotesApiModel.fromJson(await _getJson('days/$day.json'));
  }

  Future<ShiftsApiModel> fetchShifts() async {
    return ShiftsApiModel.fromJson(await _getJson('shifts.json'));
  }
}
