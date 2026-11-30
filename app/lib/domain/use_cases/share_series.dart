import 'package:equatable/equatable.dart';
import 'package:votidien/domain/models/results.dart';

/// How many lines a chart carries before it stops being readable.
const _maxLines = 5;

/// One line of a chart. A share is null on a day without this round.
class ShareSeries extends Equatable {
  const ShareSeries({required this.candidateId, required this.shares});

  final String candidateId;
  final List<int?> shares;

  @override
  List<Object> get props => [candidateId, shares];
}

/// The share of each first round, for the candidates ahead on the last day.
/// The days are ordered from the oldest to the latest.
List<ShareSeries> historySeries(List<DayResult> days) {
  final rounds = [for (final day in days) day.roundNumber(1)];
  final latest = rounds.nonNulls.lastOrNull;
  if (latest == null) return const [];

  return [
    for (final place in latest.ranking.take(_maxLines))
      ShareSeries(
        candidateId: place.candidateId,
        shares: [
          for (final round in rounds) _shareIn(round, place.candidateId),
        ],
      ),
  ];
}

int? _shareIn(RoundResult? round, String candidateId) {
  if (round == null) return null;
  final place = round.ranking.where((p) => p.candidateId == candidateId);
  return place.firstOrNull?.shareTenths ?? 0;
}
