import 'package:votidien/data/services/public_files_client.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/results.dart';
import 'package:votidien/domain/models/shifts.dart';

class ResultsRepository {
  ResultsRepository({required this._filesClient});

  final PublicFilesClient _filesClient;

  /// The closed days, oldest first.
  ///
  /// Throws [ContentUnavailable] if the file cannot be loaded.
  Future<List<DayResult>> getHistory() async {
    try {
      final days = await _filesClient.fetchHistory();
      return days.map((day) => day.result).toList();
    } on Exception {
      throw const ContentUnavailable();
    }
  }

  /// Throws [ContentUnavailable] if the file cannot be loaded.
  Future<DayVotes> getDay(String day) async {
    try {
      return (await _filesClient.fetchDay(day)).votes;
    } on Exception {
      throw const ContentUnavailable();
    }
  }

  /// Throws [ContentUnavailable] if the file cannot be loaded.
  Future<Shifts> getShifts() async {
    try {
      return (await _filesClient.fetchShifts()).shifts;
    } on Exception {
      throw const ContentUnavailable();
    }
  }
}
