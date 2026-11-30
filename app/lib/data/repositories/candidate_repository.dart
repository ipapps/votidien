import 'package:votidien/data/services/public_files_client.dart';
import 'package:votidien/domain/models/app_failures.dart';
import 'package:votidien/domain/models/candidate.dart';

class CandidateRepository {
  CandidateRepository({required this._filesClient});

  final PublicFilesClient _filesClient;

  /// The list barely changes, so one reading lasts as long as the app is open.
  List<Candidate>? _candidates;

  /// Every candidate, withdrawn ones included.
  ///
  /// Throws [ContentUnavailable] if the candidates cannot be loaded.
  Future<List<Candidate>> getCandidates() async {
    final known = _candidates;
    if (known != null) return known;
    try {
      final candidates = await _filesClient.fetchCandidates();
      return _candidates = candidates
          .map((candidate) => candidate.toDomain(_filesClient.filesUrl))
          .toList();
    } on Exception {
      throw const ContentUnavailable();
    }
  }

  /// Throws [ContentUnavailable] if the candidates cannot be loaded.
  Future<Map<String, Candidate>> getCandidatesById() async {
    final candidates = await getCandidates();
    return {for (final candidate in candidates) candidate.id: candidate};
  }
}
