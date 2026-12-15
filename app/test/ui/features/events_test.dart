import 'package:flutter_test/flutter_test.dart';
import 'package:votidien/ui/features/about/bloc/about_bloc.dart';
import 'package:votidien/ui/features/candidates/bloc/candidate_bloc.dart';
import 'package:votidien/ui/features/candidates/bloc/candidates_bloc.dart';
import 'package:votidien/ui/features/history/bloc/history_bloc.dart';
import 'package:votidien/ui/features/home/bloc/home_bloc.dart';
import 'package:votidien/ui/features/site/bloc/site_bloc.dart';
import 'package:votidien/ui/features/trends/bloc/trends_bloc.dart';
import 'package:votidien/ui/features/vote/bloc/vote_bloc.dart';
import 'package:votidien/ui/features/web_sign_in/bloc/web_sign_in_bloc.dart';

void main() {
  test('an event without a value has nothing to compare', () {
    expect(const AboutStarted().props, isEmpty);
    expect(const CandidateRequested().props, isEmpty);
    expect(const CandidatesRequested().props, isEmpty);
    expect(const HistoryRequested().props, isEmpty);
    expect(const HomeRefreshed().props, isEmpty);
    expect(const HomeBallotOpened().props, isEmpty);
    expect(const SiteBallotOpened().props, isEmpty);
    expect(const TrendsRequested().props, isEmpty);
    expect(const VoteStarted().props, isEmpty);
    expect(const WebSignInStarted().props, isEmpty);
  });
}
