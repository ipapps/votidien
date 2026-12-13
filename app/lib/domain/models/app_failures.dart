/// A public file could not be loaded, whatever the technical cause.
class ContentUnavailable implements Exception {
  const ContentUnavailable();
}

/// The server publishes a format this version of the app cannot read.
class UpdateRequired implements Exception {
  const UpdateRequired();
}

/// The action needs a session, and there is none or it has expired.
class SessionRequired implements Exception {
  const SessionRequired();
}

/// The person closed the Google or Apple window: nothing to show.
class SignInCancelled implements Exception {
  const SignInCancelled();
}

/// The sign-in failed, on the device or on the server.
class SignInFailed implements Exception {
  const SignInFailed();
}

/// The voting server could not answer.
class VoteUnavailable implements Exception {
  const VoteUnavailable();
}

/// Voting from the website is closed for now. The app still votes.
class WebVoteClosed implements Exception {
  const WebVoteClosed();
}

enum VoteRefusal { alreadyVoted, roundClosed, notAllowed }

/// The server refused this vote, and said why.
class VoteRefused implements Exception {
  const VoteRefused(this.reason);

  final VoteRefusal reason;
}
