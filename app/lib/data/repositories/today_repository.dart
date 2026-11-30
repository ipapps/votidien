import 'package:votidien/data/services/public_files_client.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/today.dart';

class TodayRepository {
  TodayRepository({required this._filesClient});

  final PublicFilesClient _filesClient;

  /// Throws [UpdateRequired] if the app is too old to read the file, and
  /// [ContentUnavailable] if it cannot be loaded. An unreachable file never
  /// means that the election is over.
  Future<Today> getToday() async {
    try {
      return (await _filesClient.fetchToday()).today;
    } on UpdateRequired {
      rethrow;
    } on Exception {
      throw const ContentUnavailable();
    }
  }

  /// Throws [ContentUnavailable] if the file cannot be loaded.
  Future<Live> getLive() async {
    try {
      return (await _filesClient.fetchLive()).live;
    } on Exception {
      throw const ContentUnavailable();
    }
  }
}
