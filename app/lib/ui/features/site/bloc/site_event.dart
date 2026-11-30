part of 'site_bloc.dart';

sealed class SiteEvent extends Equatable {
  const SiteEvent();

  @override
  List<Object> get props => [];
}

/// The page opened, the visitor retried, or the tab came back to the front.
final class SiteRefreshed extends SiteEvent {
  const SiteRefreshed();
}

/// One second went by.
final class SiteTicked extends SiteEvent {
  const SiteTicked();
}
