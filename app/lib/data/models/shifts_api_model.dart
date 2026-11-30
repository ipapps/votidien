import 'package:votidien/domain/models/shifts.dart';

VoterFlow _flow(Map<String, dynamic> json) {
  return switch (json) {
    {
      'from': final String from,
      'to': final String to,
      'voters': final int voters,
      'share_tenths': final int shareTenths,
    } =>
      VoterFlow(
        fromId: from,
        toId: to,
        voters: voters,
        shareTenths: shareTenths,
      ),
    _ => throw const FormatException('flow'),
  };
}

Loyalty _loyalty(Map<String, dynamic> json) {
  return switch (json) {
    {
      'candidate': final String candidate,
      'loyal': final int loyal,
      'voters': final int voters,
      'share_tenths': final int shareTenths,
    } =>
      Loyalty(
        candidateId: candidate,
        loyal: loyal,
        voters: voters,
        shareTenths: shareTenths,
      ),
    _ => throw const FormatException('loyalty'),
  };
}

List<VoterFlow> _flows(List<dynamic> items) {
  return items.cast<Map<String, dynamic>>().map(_flow).toList();
}

class ShiftsApiModel {
  const ShiftsApiModel(this.shifts);

  factory ShiftsApiModel.fromJson(Map<String, dynamic> json) {
    return switch (json) {
      {
        'day': final String? day,
        'daily': final List<dynamic> daily,
        'transfers': final List<dynamic> transfers,
        'loyalty': final List<dynamic> loyalty,
      } =>
        ShiftsApiModel(
          Shifts(
            day: day,
            daily: _flows(daily),
            transfers: _flows(transfers),
            loyalty: loyalty
                .cast<Map<String, dynamic>>()
                .map(_loyalty)
                .toList(),
          ),
        ),
      _ => throw const FormatException('shifts'),
    };
  }

  final Shifts shifts;
}
