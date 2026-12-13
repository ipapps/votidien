import 'package:http/http.dart' as http;

/// Outside a browser there is no script to load.
Future<void> loadScript(String url) async {
  throw UnsupportedError('Only a browser loads $url');
}

/// Outside a browser, Apple has its own system window.
Future<String> askAppleToken({
  required String clientId,
  required Uri returnUrl,
  required String nonce,
}) async {
  throw UnsupportedError('Only a browser opens the window of Apple JS');
}

/// Outside a browser there is no frame.
void tellFrame({required bool canVote}) {}

/// Outside a browser there is no cookie to send.
http.Client cookieClient() => http.Client();
